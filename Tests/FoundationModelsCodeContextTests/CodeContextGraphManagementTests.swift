import Foundation
import GraphQL
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the management part of the `codeContext` endpoint: the queries
/// `projects`, `status` and `languageServers`, and the mutations
/// `startLanguageServers`, `stopLanguageServers` and `rebuildIndex`.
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

            #expect(fields == ["rebuildIndex", "startLanguageServers", "stopLanguageServers"])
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
            let data = try await CodeContextGraphTests.data(of: "{ projects { language path } }", on: graph)

            #expect((data["projects"] as? [Any])?.isEmpty == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func projectsGivesTheLanguageAndTheDotPathOfAProjectAtTheRoot() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            try write(Self.swiftProjectMarkerSource, to: Self.swiftProjectMarker, in: context.rootDirectory)

            let data = try await CodeContextGraphTests.data(of: "{ projects { language path } }", on: graph)

            let projects = try #require(data["projects"] as? [[String: Any]])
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

            let data = try await CodeContextGraphTests.data(of: "{ projects { path } }", on: graph)

            let projects = try #require(data["projects"] as? [[String: Any]])
            #expect(projects.map { $0["path"] as? String } == [Self.nestedProjectFolder])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aProjectWithNoManagedServerHasANullLanguageServer() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            try write(Self.swiftProjectMarkerSource, to: Self.swiftProjectMarker, in: context.rootDirectory)

            let data = try await CodeContextGraphTests.data(
                of: "{ projects { languageServer { command } } }", on: graph)

            let projects = try #require(data["projects"] as? [[String: Any]])
            #expect(projects.first?["languageServer"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aProjectGivesTheServerOfItsLanguage() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "{ projects { language languageServer { command state } } }", on: graph)

            let projects = try #require(data["projects"] as? [[String: Any]])
            let server = try #require(projects.first?["languageServer"] as? [String: Any])
            #expect(server["command"] as? String == FakeRustServer.command)
            #expect(server["state"] as? String == "RUNNING")
        }
    }

    // MARK: - languageServers

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func languageServersIsEmptyForAFolderWithNoMarker() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(of: "{ languageServers { command } }", on: graph)

            #expect((data["languageServers"] as? [Any])?.isEmpty == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func languageServersGivesTheCommandTheLanguagesAndThePidOfARunningServer() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "{ languageServers { command languages state pid error attempts } }", on: graph)

            let servers = try #require(data["languageServers"] as? [[String: Any]])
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
                of: "{ languageServers { projects { language path } } }", on: graph)

            let servers = try #require(data["languageServers"] as? [[String: Any]])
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
    func stopLanguageServersStopsEachServer() async throws {
        try await Self.withRustGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "mutation { stopLanguageServers { command state pid } }", on: graph)

            let servers = try #require(data["stopLanguageServers"] as? [[String: Any]])
            #expect(servers.map { $0["command"] as? String } == [FakeRustServer.command])
            #expect(servers.map { $0["state"] as? String } == ["NOT_STARTED"])
            #expect(servers.first?["pid"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func startLanguageServersStartsEachServerAgainAfterAStop() async throws {
        try await Self.withRustGraph { graph, processState in
            _ = try await CodeContextGraphTests.data(of: "mutation { stopLanguageServers { command } }", on: graph)
            // A graceful stop makes the fake process exit. The new start gets a new process.
            await processState.setAlive(true)

            let data = try await CodeContextGraphTests.data(
                of: "mutation { startLanguageServers { command state } }", on: graph)

            let servers = try #require(data["startLanguageServers"] as? [[String: Any]])
            #expect(servers.map { $0["state"] as? String } == ["RUNNING"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theServerMutationsGiveAnEmptyListForAFolderWithNoMarker() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "mutation { stopLanguageServers { command } startLanguageServers { command } }", on: graph)

            #expect((data["stopLanguageServers"] as? [Any])?.isEmpty == true)
            #expect((data["startLanguageServers"] as? [Any])?.isEmpty == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func rebuildIndexOfOneLayerGivesTheStatusAfterThePass() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let data = try await CodeContextGraphTests.data(
                of: "mutation { rebuildIndex(input: { layer: TREE_SITTER }) { filesWalked filesParsed isDrained } }",
                on: graph)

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
                of: "mutation { rebuildIndex(input: {}) { filesEmbedded } }", on: graph)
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

    /// Writes ``rustFixtureFile`` and a Cargo manifest to a new workspace,
    /// starts a context whose Rust server runs on the fake connection, waits
    /// for the first index pass, and gives the endpoint and the liveness of
    /// the fake server process to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    private static func withRustGraph(
        _ body: (CodeContextGraph, ProcessState) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            try await withTemporaryWorkspace { binaryDirectory in
                try write(rustFixtureSource, to: rustFixtureFile, in: root)
                try FakeRustServer.writeWorkspace(root: root, binaryDirectory: binaryDirectory)
                let processState = ProcessState()
                let context = try await CodeContext<FakeLanguageServerConnection>(
                    rootDirectory: root,
                    embedder: nil,
                    selection: selectingEveryCandidateFactory(),
                    eventSource: FakeFileEventSource(),
                    autoInstall: LspAutoInstall(isEnabled: false),
                    serverSpecs: FakeRustServer.serverSpecs(searching: binaryDirectory),
                    connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: processState)
                )
                try await context.start()
                await context.waitForFirstIndexPass()
                try await withAsyncCleanup {
                    try await body(try CodeContextGraph(context: context), processState)
                } cleanup: {
                    await context.stop()
                }
            }
        }
    }
}
