import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the public factory `CodeContextTools`, and the alias tables of the
/// three tools.
struct CodeContextToolsTests {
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

    /// The number of tools that `CodeContextTools.make` gives.
    private static let toolCount = 3

    /// The number of operations of the `code_search` tool.
    private static let searchOperationCount = 9

    /// The number of operations of the `code_navigation` tool.
    private static let navigationOperationCount = 10

    /// The number of operations of the `code_index` tool.
    private static let indexOperationCount = 6

    /// The op strings of the model view of each tool (`exposure: .both`),
    /// with the name of the tool as the key: the operations that a model
    /// also sees in the noun tool `code` (Extras `docs/SHARED-SURFACES.md`,
    /// "The unified namespace", part 2). Each other operation is GraphQL
    /// only, so `code_navigation` has no model operation.
    private static let expectedModelOperations: [String: [String]] = [
        CodeSearchTool.name: ["search symbols", "search code"],
        CodeNavigationTool.name: [],
        CodeIndexTool.name: ["detect projects"],
    ]

    /// The noun that the exposure diagnostics of the group check read: the
    /// symbols of the standard search of the group `code`.
    private static let groupNoun = NounAliasTable(singular: "symbol", plural: "symbols")

    /// The old op string of `search symbols`, which a model call still
    /// selects.
    private static let oldSearchSymbolsOp = "search symbol"

    /// The op string of the fuzzy search of the symbols.
    private static let searchSymbolsOp = "search symbols"

    /// The instructions of the session of
    /// `toolsCanBeRegisteredOnALanguageModelSession`.
    private static let sessionInstructions = "Test session"

    /// The expected number of operations of each tool, with the name of the
    /// tool as the key.
    private static let expectedOperationCounts = [
        CodeSearchTool.name: searchOperationCount,
        CodeNavigationTool.name: navigationOperationCount,
        CodeIndexTool.name: indexOperationCount,
    ]

    /// The tables of one tool, as `aliasTablesAreSafe` reads them.
    private struct ToolTables {
        /// The name of the tool.
        let name: String

        /// The verb aliases of the tool, from the alias to the real verb.
        let verbAliases: [String: String]

        /// The noun aliases of the tool, from the alias to the real noun.
        let nounAliases: [String: String]

        /// The operations of the tool.
        let operations: [AnyOperation<CodeContextToolContext>]
    }

    /// The tables of the three tools and of the `code` noun tool.
    private static let toolTables = [
        ToolTables(
            name: CodeSearchTool.name,
            verbAliases: CodeSearchTool.verbAliases,
            nounAliases: CodeSearchTool.nounAliases,
            operations: CodeSearchTool.operations()
        ),
        ToolTables(
            name: CodeNavigationTool.name,
            verbAliases: CodeNavigationTool.verbAliases,
            nounAliases: CodeNavigationTool.nounAliases,
            operations: CodeNavigationTool.operations()
        ),
        ToolTables(
            name: CodeIndexTool.name,
            verbAliases: CodeIndexTool.verbAliases,
            nounAliases: CodeIndexTool.nounAliases,
            operations: CodeIndexTool.operations()
        ),
        ToolTables(
            name: CodeTool.name,
            verbAliases: CodeTool.verbAliases,
            nounAliases: CodeTool.nounAliases,
            operations: CodeTool.operations()
        ),
    ]

    /// Indexes the fixture, makes the three tools, and gives them to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withTools(_ body: ([any Tool]) async throws -> Void) async throws {
        try await ToolTest.withStartedContext(
            source: fixtureSource,
            file: fixtureFile,
            embeddingDimension: embeddingDimension
        ) { context in
            try await body(try CodeContextTools.make(context: context))
        }
    }

    /// Makes a parameter name comparable, as the resolver makes it: all
    /// lowercase, with no `_` and no `-`.
    ///
    /// - Parameter name: A parameter name, or an alias of one.
    /// - Returns: The comparable form of `name`.
    private static func normalized(_ name: String) -> String {
        name.lowercased().filter { $0 != "_" && $0 != "-" }
    }

    // MARK: - The factory

    @Test
    func makeReturnsTheThreeNamedTools() async throws {
        try await Self.withTools { tools in
            #expect(tools.count == Self.toolCount)
            #expect(tools.map { $0.name } == CodeContextTools.toolNames)
            #expect(CodeContextTools.toolNames == ["code_search", "code_navigation", "code_index"])
        }
    }

    @Test
    func eachToolHasTheExpectedOperationCount() async throws {
        try await Self.withTools { tools in
            for tool in tools {
                let fused = try #require(tool as? any OperationDescribing)

                #expect(
                    fused.operationDescriptors.count == Self.expectedOperationCounts[fused.name], "tool: \(fused.name)")
            }
        }
    }

    @Test
    func operationNamesMatchTheTools() async throws {
        try await Self.withTools { tools in
            #expect(CodeContextTools.operationNames.count == Self.toolCount)

            for tool in tools {
                let fused = try #require(tool as? any OperationDescribing)

                #expect(
                    CodeContextTools.operationNames[fused.name] == fused.operationDescriptors.map(\.opString),
                    "tool: \(fused.name)"
                )
            }
        }
    }

    // MARK: - The exposure

    /// The group check gives no exposure diagnostic for any tool: each
    /// operation states its exposure.
    @Test
    func eachOperationStatesItsExposure() async throws {
        try await Self.withTools { tools in
            let groups = tools.compactMap { tool in tool as? any GraphQLCatalogGroupProviding }.flatMap(\.graphQLGroups)
            let group = try #require(groups.first)
            let diagnostics = tools.compactMap { tool in tool as? any OperationDescribing }.flatMap { tool in
                GraphQLCatalogGroupConformance.diagnostics(group: group, tool: tool, noun: Self.groupNoun)
            }

            #expect(diagnostics == [])
        }
    }

    /// The model view of each tool has only its operations with the
    /// exposure `.both`.
    @Test
    func theModelViewOfEachToolIsItsOperationsOfBothSurfaces() async throws {
        try await Self.withTools { tools in
            let modelViews = Dictionary(
                uniqueKeysWithValues: tools.compactMap { tool in tool as? any OperationDescribing }.map { tool in
                    (tool.name, tool.modelOperationDescriptors.map(\.opString))
                })

            #expect(modelViews == Self.expectedModelOperations)
        }
    }

    /// A model call of the old op string `search symbol` runs
    /// `search symbols`.
    @Test
    func theOldSearchSymbolOpRunsSearchSymbols() async throws {
        try await Self.withTools { tools in
            let tool = try #require(tools.first { tool in tool.name == CodeSearchTool.name } as? any OperationDescribing)
            let descriptor = tool.operationDescriptor(
                for: GeneratedContent(properties: ["op": Self.oldSearchSymbolsOp, "query": "greet"]))

            #expect(descriptor?.opString == Self.searchSymbolsOp)
        }
    }

    @Test
    func toolsCanBeRegisteredOnALanguageModelSession() async throws {
        try await Self.withTools { tools in
            let session = LanguageModelSession(tools: tools, instructions: Self.sessionInstructions)

            #expect(session.transcript.isEmpty == false)
        }
    }

    // MARK: - The alias tables

    @Test
    func aliasTablesAreSafe() {
        for tables in Self.toolTables {
            let verbs = Set(tables.operations.map(\.verb))
            let nouns = Set(tables.operations.map(\.noun))

            for (alias, verb) in tables.verbAliases {
                #expect(verbs.contains(alias) == false, "\(tables.name): the verb alias `\(alias)` is a real verb")
                #expect(verbs.contains(verb), "\(tables.name): the verb alias `\(alias)` names no real verb")
            }
            for (alias, noun) in tables.nounAliases {
                #expect(nouns.contains(alias) == false, "\(tables.name): the noun alias `\(alias)` is a real noun")
                #expect(nouns.contains(noun), "\(tables.name): the noun alias `\(alias)` names no real noun")
            }
            for operation in tables.operations {
                Self.expectParameterAliasesAreSafe(of: operation, in: tables.name)
            }
        }
    }

    /// Expects that no alias of a parameter of `operation` normalizes to the
    /// name of another parameter, or to an alias of another parameter.
    ///
    /// Such an alias would make the resolver give the value to the wrong
    /// parameter. Two aliases of the same parameter cannot do this, because
    /// they both name that one parameter.
    ///
    /// - Parameters:
    ///   - operation: The operation to examine.
    ///   - toolName: The name of the tool, for the message of a failure.
    private static func expectParameterAliasesAreSafe(
        of operation: AnyOperation<CodeContextToolContext>,
        in toolName: String
    ) {
        var ownerOfKey: [String: String] = [:]
        for parameter in operation.parameters {
            ownerOfKey[normalized(parameter.name)] = parameter.name
        }
        for parameter in operation.parameters {
            for alias in parameter.aliases {
                let owner = ownerOfKey[normalized(alias)]

                #expect(
                    owner == nil || owner == parameter.name,
                    "\(toolName) `\(operation.opString)`: the alias `\(alias)` of `\(parameter.name)` also names `\(owner ?? "")`"
                )
                ownerOfKey[normalized(alias)] = parameter.name
            }
        }
    }
}
