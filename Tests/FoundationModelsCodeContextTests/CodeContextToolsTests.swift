import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the public factory `CodeContextTools`, which gives the `code` noun
/// tool, and the alias tables of that tool.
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

    /// The name of the one tool that `CodeContextTools.make` gives.
    private static let toolName = "code"

    /// The declared op strings of the one tool, in the order of its fused
    /// schema.
    private static let operationNames = ["search code", "search symbols", "detect projects"]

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

    /// Indexes the fixture, makes the tools of `CodeContextTools.make`, and
    /// gives them to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withTools(_ body: ([any Tool]) async throws -> Void) async throws {
        try await ToolTest.withStartedContext(
            source: fixtureSource,
            file: fixtureFile,
            embeddingDimension: embeddingDimension
        ) { context in
            try await body(try CodeContextTools.make(context: context, graph: try CodeContextGraph(context: context)))
        }
    }

    /// Indexes the fixture, and gives the one tool of `CodeContextTools.make`
    /// to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws, or a failure of
    ///   `#require` when the tools are not one `OperationDescribing` tool.
    private static func withCodeTool(_ body: (any OperationDescribing) async throws -> Void) async throws {
        try await withTools { tools in
            let tool = try #require(tools.count == 1 ? tools.first as? any OperationDescribing : nil)
            try await body(tool)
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

    /// `make` gives one tool, the `code` noun tool, named as `toolNames`
    /// names it.
    @Test
    func makeReturnsTheCodeTool() async throws {
        try await Self.withTools { tools in
            #expect(tools.map(\.name) == [Self.toolName])
        }
    }

    /// `toolNames` names the one tool of `make`.
    @Test
    func theToolNamesAreTheCodeTool() {
        #expect(CodeContextTools.toolNames == [Self.toolName])
    }

    /// The one tool has the three operations of the noun `code`.
    @Test
    func theToolHasTheThreeOperationsOfTheNoun() async throws {
        try await Self.withCodeTool { tool in
            #expect(tool.operationDescriptors.map(\.opString) == Self.operationNames)
        }
    }

    /// `operationNames` gives the op strings of the one tool, by its name.
    @Test
    func operationNamesMatchTheTool() async throws {
        try await Self.withCodeTool { tool in
            #expect(CodeContextTools.operationNames == [tool.name: tool.operationDescriptors.map(\.opString)])
        }
    }

    // MARK: - The exposure

    /// The group check gives no exposure diagnostic for the tool: each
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

    /// The model view of the tool is each of its operations: each one has
    /// the exposure `.both`.
    @Test
    func theModelViewOfTheToolIsEachOperation() async throws {
        try await Self.withCodeTool { tool in
            #expect(tool.modelOperationDescriptors.map(\.opString) == Self.operationNames)
        }
    }

    /// A model call of the old op string `search symbol` runs
    /// `search symbols`.
    @Test
    func theOldSearchSymbolOpRunsSearchSymbols() async throws {
        try await Self.withCodeTool { tool in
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

    /// No verb alias or noun alias of the `code` tool is a real verb or noun
    /// of the tool, and each one names a real verb or noun.
    @Test
    func theAliasTablesOfTheCodeToolAreSafe() {
        let operations = CodeTool.operations()
        let verbs = Set(operations.map(\.verb))
        let nouns = Set(operations.map(\.noun))

        for (alias, verb) in CodeTool.verbAliases {
            #expect(verbs.contains(alias) == false, "the verb alias `\(alias)` is a real verb")
            #expect(verbs.contains(verb), "the verb alias `\(alias)` names no real verb")
        }
        for (alias, noun) in CodeTool.nounAliases {
            #expect(nouns.contains(alias) == false, "the noun alias `\(alias)` is a real noun")
            #expect(nouns.contains(noun), "the noun alias `\(alias)` names no real noun")
        }
    }

    /// No parameter alias of an operation of the package, those of the
    /// `code` tool and those that only the marks of the endpoint read, names
    /// another parameter of its operation.
    @Test(arguments: CodeContextGraph.markOperationSets.flatMap(\.operations).map(\.opString))
    func theParameterAliasesOfTheOperationAreSafe(opString: String) throws {
        let operation = try #require(
            CodeContextGraph.markOperationSets.flatMap(\.operations).first { operation in
                operation.opString == opString
            })

        Self.expectParameterAliasesAreSafe(of: operation)
    }

    /// Expects that no alias of a parameter of `operation` normalizes to the
    /// name of another parameter, or to an alias of another parameter.
    ///
    /// Such an alias would make the resolver give the value to the wrong
    /// parameter. Two aliases of the same parameter cannot do this, because
    /// they both name that one parameter.
    ///
    /// - Parameter operation: The operation to examine.
    private static func expectParameterAliasesAreSafe(of operation: AnyOperation<CodeContextToolContext>) {
        var ownerOfKey: [String: String] = [:]
        for parameter in operation.parameters {
            ownerOfKey[normalized(parameter.name)] = parameter.name
        }
        for parameter in operation.parameters {
            for alias in parameter.aliases {
                let owner = ownerOfKey[normalized(alias)]

                #expect(
                    owner == nil || owner == parameter.name,
                    "`\(operation.opString)`: the alias `\(alias)` of `\(parameter.name)` also names `\(owner ?? "")`"
                )
                ownerOfKey[normalized(alias)] = parameter.name
            }
        }
    }
}
