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

    /// A call that lists the symbols of the fixture.
    private static let listCall = GeneratedContent(properties: ["op": "list symbol", "file": fixtureFile])

    /// A call with a verb alias of the tool: `lookup` is `get`.
    private static let aliasCall = GeneratedContent(properties: ["op": "lookup symbol", "query": "greet"])

    /// The op string that ``aliasCall`` runs.
    private static let aliasedOperation = "get symbol"

    // MARK: - Tests

    /// A model call gives what the tool beneath gives.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aModelCallGivesTheResultOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            let result = try await tool.call(arguments: Self.listCall)

            #expect(result == (try await tool.operationTool.call(arguments: Self.listCall)))
        }
    }

    /// A host call gives what the tool beneath gives.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aHostCallGivesTheResultOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            let result = try await tool.perform(Self.listCall)

            #expect(result == (try await tool.operationTool.perform(Self.listCall)))
        }
    }

    /// A call has the mount that the tool beneath declares for it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCallHasTheMountOfTheToolBeneath() async throws {
        try await Self.withGroupTool { tool in
            #expect(tool.mount(for: Self.listCall) == tool.operationTool.mount(for: Self.listCall))
        }
    }

    /// The operation of a call with a verb alias is the operation that the
    /// tool beneath runs for it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aVerbAliasFindsTheOperationOfTheToolBeneath() async throws {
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
        try await ToolTest.withStartedContext(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension
        ) { context in
            let tools = try CodeContextTools.make(
                context: context, includesSchemaInInstructions: includesSchemaInInstructions)
            let tool = try #require(tools.lazy.compactMap { tool in tool as? CodeContextGroupTool }.first)
            try await body(tool)
        }
    }
}
