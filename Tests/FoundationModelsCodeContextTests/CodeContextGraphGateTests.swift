import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the gate of the direct doors of the `codeContext` endpoint:
/// `execute` and `subscribe` run `GraphQLGate.check` with the unknown-caller
/// rule before they run a document, so a host that calls the endpoint
/// directly does not go around the gate of the composed endpoint.
///
/// Each test runs the `stopLanguageServers` mutation on an endpoint over
/// ``StopSpyOperating``, whose count of stops tells if the mutation ran.
struct CodeContextGraphGateTests {
    // MARK: - Constants

    /// The mutation of each test.
    private static let stopDocument = "mutation { stopLanguageServers { command } }"

    // MARK: - Origins

    /// A caller of the direct door whose origin the gate knows.
    enum KnownOrigin: String, CaseIterable, CustomTestStringConvertible {
        /// A person: the call has a viewer.
        case person

        /// A root model run: the call has a `ToolContext` with no parent
        /// session.
        case rootModelRun

        /// A child agent run: the call has a `ToolContext` with a parent
        /// session.
        case childRun

        /// The name of the origin in the test report.
        var testDescription: String {
            rawValue
        }
    }

    // MARK: - execute

    /// A known caller runs the mutation: the stop is called one time.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: KnownOrigin.allCases)
    func aKnownCallerRunsTheMutation(origin: KnownOrigin) async throws {
        let spy = StopSpyOperating()
        let graph = try Self.graph(over: spy)

        _ = try await Self.run(Self.stopDocument, on: graph, from: origin)

        #expect(await spy.stops.value == 1)
    }

    /// An unknown caller (no viewer, no `ToolContext`, not a child run) gets
    /// `UNKNOWN_CALLER`.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anUnknownCallerGetsUnknownCaller() async throws {
        let graph = try Self.graph(over: StopSpyOperating())

        let response = try await graph.execute(
            query: Self.stopDocument, variables: [:], operationName: nil, viewer: nil)

        #expect(try CodeContextGraphTests.codes(of: response) == [GraphQLFieldDenial.unknownCallerCode])
    }

    /// The mutation of an unknown caller applies nothing: the stop is never
    /// called.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theMutationOfAnUnknownCallerAppliesNothing() async throws {
        let spy = StopSpyOperating()
        let graph = try Self.graph(over: spy)

        _ = try await graph.execute(query: Self.stopDocument, variables: [:], operationName: nil, viewer: nil)

        #expect(await spy.stops.value == 0)
    }

    // MARK: - subscribe

    /// The gate runs on `subscribe` too. A feed changes nothing, so the
    /// unknown-caller rule lets a subscription pass, and the marks of this
    /// endpoint refuse no subscription: each mark allows an external viewer,
    /// and none is person-only or parent-only. A mutation document sent to
    /// this door is the call that the gate refuses: the stream gives one
    /// response with `UNKNOWN_CALLER`.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anUnknownCallerGetsUnknownCallerThroughSubscribe() async throws {
        let graph = try Self.graph(over: StopSpyOperating())

        let response = try await Self.firstSubscribeResponse(of: Self.stopDocument, on: graph)

        #expect(try CodeContextGraphTests.codes(of: response) == [GraphQLFieldDenial.unknownCallerCode])
    }

    // MARK: - Helpers

    /// Makes the endpoint over a fake.
    ///
    /// - Parameter operating: The fake that each field calls.
    /// - Returns: The endpoint.
    /// - Throws: An error of the schema builder.
    private static func graph(over operating: StopSpyOperating) throws -> CodeContextGraph {
        try CodeContextGraph(
            operating: operating, rootDirectory: FileManager.default.temporaryDirectory, changeLog: ChangeLog())
    }

    /// Gives the first response of a document that an unknown caller sends
    /// to `subscribe`.
    ///
    /// - Parameters:
    ///   - document: The document.
    ///   - graph: The endpoint.
    /// - Returns: The JSON text of the first response.
    /// - Throws: A fault of the endpoint, or a failure of `#require` when the
    ///   stream ends with no response.
    private static func firstSubscribeResponse(of document: String, on graph: CodeContextGraph) async throws -> String {
        let stream = try await graph.subscribe(query: document, variables: [:], operationName: nil, viewer: nil)
        var iterator = stream.makeAsyncIterator()
        return try #require(try await iterator.next())
    }

    /// Runs one document from a known origin.
    ///
    /// - Parameters:
    ///   - document: The document.
    ///   - graph: The endpoint.
    ///   - origin: The caller.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint, or of the child run.
    private static func run(
        _ document: String, on graph: CodeContextGraph, from origin: KnownOrigin
    ) async throws -> String {
        switch origin {
        case .person:
            return try await CodeContextGraphTests.run(document, on: graph, as: CodeContextGraphTests.person)
        case .rootModelRun:
            return try await ToolContext.$current.withValue(RunContexts.modelRun()) {
                try await graph.execute(query: document, variables: [:], operationName: nil, viewer: nil)
            }
        case .childRun:
            return try await ToolContext.$current.withValue(try await RunContexts.childRun()) {
                try await graph.execute(query: document, variables: [:], operationName: nil, viewer: nil)
            }
        }
    }
}
