import Foundation
import FoundationModels
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests that the tool that gives the group `code` is the fused tool beneath
/// it, unchanged for a model and for a host.
struct CodeContextGroupToolTests {
    // MARK: - Constants

    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Greeter.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// A fixture with one type and one method.
    private static let fixtureSource = """
        struct Greeter {
            func greet() -> String {
                "hello"
            }
        }
        """

    /// A call that searches the symbols of the fixture: an operation of the
    /// model view of the tool.
    private static let searchCall = GeneratedContent(properties: ["op": "search symbols", "query": "greet"])

    /// A call with a noun alias of the tool: `source` is `code`.
    private static let aliasCall = GeneratedContent(properties: ["op": "search source", "query": "greet"])

    /// The op string that ``aliasCall`` runs.
    private static let aliasedOperation = "search code"

    /// A document of the group that searches the symbols of the fixture: it
    /// loads the symbols into the symbol catalog of the endpoint that
    /// answers it.
    private static let searchSymbolsDocument = #"{ searchSymbols(query: "greet") { items { name } } }"#

    /// The error of a read of the symbols that the test does not expect: the
    /// catalog of the host's graph reads the symbols again only when no
    /// document loaded them at the newest change.
    private struct SymbolsReadAgain: Error {}

    // MARK: - Tests

    /// A model call gives what the tool beneath gives.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aModelCallGivesTheResultOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            let result = try await tool.call(arguments: Self.searchCall)

            #expect(result == (try await tool.operationTool.call(arguments: Self.searchCall)))
        }
    }

    /// A host call gives what the tool beneath gives.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aHostCallGivesTheResultOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            let result = try await tool.perform(Self.searchCall)

            #expect(result == (try await tool.operationTool.perform(Self.searchCall)))
        }
    }

    /// A call has the mount that the tool beneath declares for it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCallHasTheMountOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            #expect(tool.mount(for: Self.searchCall) == tool.operationTool.mount(for: Self.searchCall))
        }
    }

    /// The operation of a call with a noun alias is the operation that the
    /// tool beneath runs for it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aNounAliasFindsTheOperationOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            #expect(tool.operationDescriptor(for: Self.aliasCall)?.opString == Self.aliasedOperation)
        }
    }

    /// The tool keeps the choice of the host about the schema in the prompt.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: [false, true])
    func theToolKeepsTheSchemaChoiceOfTheHost(includesSchema: Bool) async throws {
        try await Self.withGroupTool(includesSchemaInInstructions: includesSchema) { tool in
            #expect(tool.includesSchemaInInstructions == includesSchema)
        }
    }

    /// The group of the tool is the graph that the host gave: its endpoint
    /// has the one symbol catalog of that graph, not the catalog of a second
    /// endpoint over the same context.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupIsTheGraphOfTheHost() async throws {
        try await Self.withHostGraph { tool, hostGraph in
            let group = try #require(tool.graphQLGroups.first)
            let endpoint = try #require(group.endpoint(nil) as? CodeContextGraph)

            #expect(endpoint.api.resolver.symbolCatalog === hostGraph.api.resolver.symbolCatalog)
        }
    }

    /// A document through the group of the tool is answered by the graph of
    /// the host: the document loads the symbols into the catalog of the
    /// host's graph, so that catalog does not read them again at the same
    /// change.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDocumentThroughTheGroupIsAnsweredByTheGraphOfTheHost() async throws {
        try await Self.withHostGraph { tool, hostGraph in
            let group = try #require(tool.graphQLGroups.first)
            _ = try await group.endpoint(nil).execute(
                query: Self.searchSymbolsDocument, variables: [:], operationName: nil, viewer: nil)
            let resolver = hostGraph.api.resolver
            let cursor = try await resolver.changeLog.cursor(for: .trusted)

            await #expect(throws: Never.self) {
                _ = try await resolver.symbolCatalog.searcher(at: cursor) { throw SymbolsReadAgain() }
            }
        }
    }

    // MARK: - Helpers

    /// Indexes the fixture, makes the tools, and gives the tool that gives
    /// the group to `body`.
    ///
    /// - Parameters:
    ///   - includesSchemaInInstructions: The choice of the host about the
    ///     schema of each tool in the prompt.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws, or a failure of
    ///   `#require` when no tool gives the group.
    private static func withGroupTool(
        includesSchemaInInstructions: Bool = CodeContextDefaults.includesSchemaInInstructions,
        _ body: (CodeContextGroupTool) async throws -> Void
    ) async throws {
        try await withHostGraph(includesSchemaInInstructions: includesSchemaInInstructions) { tool, _ in
            try await body(tool)
        }
    }

    /// Indexes the fixture, makes the graph of the host over the context,
    /// makes the tools over that graph, and gives the tool that gives the
    /// group and the graph of the host to `body`.
    ///
    /// - Parameters:
    ///   - includesSchemaInInstructions: The choice of the host about the
    ///     schema of each tool in the prompt.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws, or a failure of
    ///   `#require` when no tool gives the group.
    private static func withHostGraph(
        includesSchemaInInstructions: Bool = CodeContextDefaults.includesSchemaInInstructions,
        _ body: (CodeContextGroupTool, CodeContextGraph) async throws -> Void
    ) async throws {
        try await ToolTest.withStartedContext(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension
        ) { context in
            let hostGraph = try CodeContextGraph(context: context)
            let tools = try CodeContextTools.make(
                context: context, graph: hostGraph, includesSchemaInInstructions: includesSchemaInInstructions)
            let tool = try #require(tools.lazy.compactMap { tool in tool as? CodeContextGroupTool }.first)
            try await body(tool, hostGraph)
        }
    }
}
