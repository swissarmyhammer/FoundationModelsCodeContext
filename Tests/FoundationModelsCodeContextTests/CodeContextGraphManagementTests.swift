import Foundation
import GraphQL
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the management part of the `codeContext` endpoint: the queries
/// `projects`, `status` and `lspStatus`, and the mutations
/// `startLsp`, `stopLsp` and `rebuildIndex`.
///
/// A test of the index uses the fixture of ``CodeContextGraphTests``, which
/// has no project marker, thus no language server starts. A test of a server
/// uses ``FakeRustServer``: a Cargo manifest and a fake binary, served by the
/// fake connection factory.
struct CodeContextGraphManagementTests {
    // MARK: - Constants

    /// The number of files of the fixture of ``CodeContextGraphTests``.
    private static let fixtureFileCount = 1

    /// The marker file that makes the workspace a Swift project.
    private static let swiftProjectMarker = "Package.swift"

    /// The text of ``swiftProjectMarker``.
    private static let swiftProjectMarkerSource = "// swift-tools-version: 6.2\n"

    /// The language of a Swift project.
    private static let swiftLanguage = "swift"

    /// The language of a Rust project.
    private static let rustLanguage = "rust"

    /// The path of a project at the root of the session folder.
    private static let rootProjectPath = "."

    /// The folder of a nested Swift project.
    private static let nestedProjectFolder = "Tools"

    /// The fixture of a server test: one Rust file, thus the index has a
    /// file of the language of the server.
    private static let rustFixtureFile = "lib.rs"

    /// The source of ``rustFixtureFile``.
    private static let rustFixtureSource = "fn greet() -> i32 {\n    1\n}\n"

    // MARK: - Schema

    /// The endpoint has one `Mutation` type, with the three management
    /// mutations.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theSchemaHasTheThreeManagementMutations() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let schema = try buildSchema(source: graph.schema)
            let mutation = try #require(schema.mutationType)
            let fields = try mutation.fields().keys.sorted()

            #expect(fields == ["rebuildIndex", "startLsp", "stopLsp"])
        }
    }

    // MARK: - status

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func statusGivesTheProgressOfTheIndex() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "{ status { filesWalked filesParsed filesLspUnavailable isEmbeddingEnabled isDrained } }",
                on: graph)

            let status = try #require(data["status"] as? [String: Any])
            #expect(status["filesWalked"] as? Int == Self.fixtureFileCount)
            #expect(status["filesParsed"] as? Int == Self.fixtureFileCount)
            #expect(status["isEmbeddingEnabled"] as? Bool == true)
            #expect(status["isDrained"] as? Bool == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func statusGivesTheSameCountsAsTheEngine() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            let engine = await context.indexStatus()

            let data = try await CodeContextGraphTests.data(
                of: "{ status { filesEmbedded filesLspIndexed filesLspUnavailable } }", on: graph)

            let status = try #require(data["status"] as? [String: Any])
            #expect(status["filesEmbedded"] as? Int == engine.filesEmbedded)
            #expect(status["filesLspIndexed"] as? Int == engine.filesLspIndexed)
            #expect(status["filesLspUnavailable"] as? Int == engine.filesLspUnavailable)
        }
    }

    // MARK: - projects

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func projectsIsEmptyForAFolderWithNoMarker() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(of: "{ projects { items { language path } } }", on: graph)

            #expect(Self.projectItems(of: data).isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func projectsGivesTheLanguageAndTheDotPathOfAProjectAtTheRoot() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            try write(Self.swiftProjectMarkerSource, to: Self.swiftProjectMarker, in: context.rootDirectory)

            let data = try await CodeContextGraphTests.data(of: "{ projects { items { language path } } }", on: graph)

            let projects = Self.projectItems(of: data)
            #expect(projects.count == 1)
            #expect(projects.first?["language"] as? String == Self.swiftLanguage)
            #expect(projects.first?["path"] as? String == Self.rootProjectPath)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func projectsGivesThePathOfANestedProjectRelativeToTheFolder() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            try write(
                Self.swiftProjectMarkerSource, to: "\(Self.nestedProjectFolder)/\(Self.swiftProjectMarker)",
                in: context.rootDirectory)

            let data = try await CodeContextGraphTests.data(of: "{ projects { items { path } } }", on: graph)

            let projects = Self.projectItems(of: data)
            #expect(projects.map { $0["path"] as? String } == [Self.nestedProjectFolder])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aProjectWithNoManagedServerHasANullLanguageServer() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            try write(Self.swiftProjectMarkerSource, to: Self.swiftProjectMarker, in: context.rootDirectory)

            let data = try await CodeContextGraphTests.data(
                of: "{ projects { items { languageServer { command } } } }", on: graph)

            let projects = Self.projectItems(of: data)
            #expect(projects.first?["languageServer"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aProjectGivesTheServerOfItsLanguage() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "{ projects { items { language languageServer { command state } } } }", on: graph)

            let projects = Self.projectItems(of: data)
            let server = try #require(projects.first?["languageServer"] as? [String: Any])
            #expect(server["command"] as? String == FakeRustServer.command)
            #expect(server["state"] as? String == "RUNNING")
        }
    }

    // MARK: - lspStatus

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func lspStatusIsEmptyForAFolderWithNoMarker() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(of: "{ lspStatus { command } }", on: graph)

            #expect((data["lspStatus"] as? [Any])?.isEmpty == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func lspStatusGivesTheCommandTheLanguagesAndThePidOfARunningServer() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "{ lspStatus { command languages state pid error attempts } }", on: graph)

            let servers = try #require(data["lspStatus"] as? [[String: Any]])
            let server = try #require(servers.first)
            #expect(servers.count == 1)
            #expect(server["command"] as? String == FakeRustServer.command)
            #expect(server["languages"] as? [String] == [Self.rustLanguage])
            #expect(server["state"] as? String == "RUNNING")
            #expect(server["pid"] as? Int == Int(FakeRustServer.pid))
            #expect(server["error"] is NSNull)
            #expect(server["attempts"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aLanguageServerGivesTheProjectsOfItsLanguages() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "{ lspStatus { projects { language path } } }", on: graph)

            let servers = try #require(data["lspStatus"] as? [[String: Any]])
            let projects = try #require(servers.first?["projects"] as? [[String: Any]])
            #expect(projects.map { $0["language"] as? String } == [Self.rustLanguage])
            #expect(projects.map { $0["path"] as? String } == [Self.rootProjectPath])
        }
    }

    /// A failed server gives its reason and its count of failures, and no
    /// pid.
    @Test
    func aFailedServerGivesItsReasonAndItsAttempts() {
        let reason = "the handshake failed"
        let attempts = 2

        let state = CodeContextGraphServerState(.failed(reason: reason, attempts: attempts))

        #expect(state.state == .failed)
        #expect(state.error == reason)
        #expect(state.attempts == attempts)
        #expect(state.pid == nil)
    }

    /// A failed daemon gives the failed case, which carries the reason and
    /// the count of failures.
    @Test
    func aFailedDaemonGivesTheFailedCaseWithItsReasonAndItsAttempts() {
        let reason = "the handshake failed"
        let attempts = 2

        let state = CodeContextGraphServerState(.failed(reason: reason, attempts: attempts))

        #expect(state == .failed(error: reason, attempts: attempts))
    }

    /// A running daemon gives the running case, which carries the pid.
    @Test
    func aRunningDaemonGivesTheRunningCaseWithItsPid() {
        let state = CodeContextGraphServerState(.running(pid: FakeRustServer.pid))

        #expect(state == .running(pid: Int(FakeRustServer.pid)))
    }

    // MARK: - The mutations

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func stopLspStopsEachServer() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "mutation { stopLsp { command state pid } }", on: graph,
                as: CodeContextGraphTests.person)

            let servers = try #require(data["stopLsp"] as? [[String: Any]])
            #expect(servers.map { $0["command"] as? String } == [FakeRustServer.command])
            #expect(servers.map { $0["state"] as? String } == ["NOT_STARTED"])
            #expect(servers.first?["pid"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func startLspStartsEachServerAgainAfterAStop() async throws {
        try await Self.withRustGraph { graph, processState in
            _ = try await CodeContextGraphTests.data(
                of: "mutation { stopLsp { command } }", on: graph, as: CodeContextGraphTests.person)
            // A graceful stop makes the fake process exit. The new start gets a new process.
            await processState.setAlive(true)

            let data = try await CodeContextGraphTests.data(
                of: "mutation { startLsp { command state } }", on: graph, as: CodeContextGraphTests.person)

            let servers = try #require(data["startLsp"] as? [[String: Any]])
            #expect(servers.map { $0["state"] as? String } == ["RUNNING"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theServerMutationsGiveAnEmptyListForAFolderWithNoMarker() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "mutation { stopLsp { command } startLsp { command } }", on: graph,
                as: CodeContextGraphTests.person)

            #expect((data["stopLsp"] as? [Any])?.isEmpty == true)
            #expect((data["startLsp"] as? [Any])?.isEmpty == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func rebuildIndexOfOneLayerGivesTheStatusAfterThePass() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "mutation { rebuildIndex(input: { layer: TREE_SITTER }) { filesWalked filesParsed isDrained } }",
                on: graph, as: CodeContextGraphTests.person)

            let status = try #require(data["rebuildIndex"] as? [String: Any])
            #expect(status["filesWalked"] as? Int == Self.fixtureFileCount)
            #expect(status["filesParsed"] as? Int == Self.fixtureFileCount)
            #expect(status["isDrained"] as? Bool == true)
        }
    }

    /// An omitted layer is `ALL`: the rebuild marks the files dirty, and the
    /// pass indexes them again and records a change of the index.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func rebuildIndexWithNoLayerIndexesTheFilesAgain() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let before = try await CodeContextGraphTests.data(of: "{ cursor }", on: graph)["cursor"] as? String

            let data = try await CodeContextGraphTests.data(
                of: "mutation { rebuildIndex(input: {}) { filesEmbedded } }", on: graph, as: CodeContextGraphTests.person)
            let after = try await CodeContextGraphTests.data(of: "{ cursor }", on: graph)["cursor"] as? String

            let status = try #require(data["rebuildIndex"] as? [String: Any])
            #expect(status["filesEmbedded"] as? Int == Self.fixtureFileCount)
            #expect(after != before)
        }
    }

    @Test
    func eachRebuildLayerOfTheSchemaIsALayerOfTheEngine() {
        let layers = CodeContextGraphRebuildLayer.allCases.map(\.layer)

        #expect(Set(layers) == Set(RebuildLayer.allCases))
    }

    // MARK: - Setup

    /// Gives the items of the page that the field `projects` answered.
    ///
    /// - Parameter data: The `data` of the response.
    /// - Returns: The projects of the page, or none when the page is not
    ///   there.
    private static func projectItems(of data: [String: Any]) -> [[String: Any]] {
        (data["projects"] as? [String: Any])?["items"] as? [[String: Any]] ?? []
    }

    /// Gives the endpoint over ``rustFixtureFile``, with a Rust server on the
    /// fake connection, and the liveness of the fake server process to
    /// `body`, through `CodeContextGraphTests.withRustGraph(source:file:configureConnection:_:)`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    private static func withRustGraph(
        _ body: (CodeContextGraph, ProcessState) async throws -> Void
    ) async throws {
        try await CodeContextGraphTests.withRustGraph(source: rustFixtureSource, file: rustFixtureFile, body)
    }
}
