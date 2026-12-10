import FoundationModelsExtras
import GraphQL
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the marks of the fields of the `codeContext` endpoint: each root
/// field has a mark with the declared facts of the operation that does its
/// work, so that the gate of a host checks each field by its declared work.
struct CodeContextGraphFieldMarksTests {
    // MARK: - Constants

    /// The root types of the endpoint whose fields each need a mark.
    private static let rootTypes = ["Query", "Mutation", "Subscription"]

    /// A document of each mutation of the endpoint, by its coordinate.
    private static let mutationDocuments = [
        "Mutation.startLanguageServers": "mutation { startLanguageServers { command } }",
        "Mutation.stopLanguageServers": "mutation { stopLanguageServers { command } }",
        "Mutation.rebuildIndex": "mutation { rebuildIndex(input: { layer: ALL }) { filesWalked } }",
    ]

    /// The mutations that change only local state: they stop local
    /// processes or change the local index, and reach no network.
    private static let localMutations = ["Mutation.rebuildIndex", "Mutation.stopLanguageServers"]

    /// The mutation that can reach the network: a start of the language
    /// servers can install a missing server with a package manager.
    private static let networkMutation = "Mutation.startLanguageServers"

    /// The facts that a local mutation never has.
    private static let localForbiddenFacts: Set<OperationFact> = [.network, .send]

    /// The fields that give content, each with the op string of the read
    /// operation that gives it.
    private static let contentFields = [
        "Query.symbol": "get symbol",
        "Query.searchCode": "search code",
        "Query.grep": "grep code",
        "Query.queryAst": "query ast",
        "Query.duplicates": "find duplicates",
        "Symbol.source": "get symbol",
        "CodeFile.diagnostics": "get diagnostics",
        "Position.codeActions": "get code_actions",
        "Position.renameEdits": "get rename_edits",
    ]

    /// The fields that walk the call graph of a symbol, at any depth, and
    /// thus run `get callgraph`.
    private static let callGraphFields = ["Symbol.callers", "Symbol.callees"]

    /// The op string of the walk of the call graph of a symbol.
    private static let callGraphOperation = "get callgraph"

    /// Each field below a root field whose resolver runs an operation, with
    /// the op string of the operation: the navigation edges of a symbol and
    /// of a position, each `symbol` edge and outline that reads the symbols
    /// of a file, the content edges, and the edges between the language
    /// servers and the projects.
    private static let nestedFields = [
        "Symbol.source": "get symbol",
        "Symbol.hover": "get hover",
        "Symbol.definition": "get definition",
        "Symbol.typeDefinition": "get type_definition",
        "Symbol.references": "get references",
        "Symbol.implementations": "get implementations",
        "Symbol.callers": "get callgraph",
        "Symbol.callees": "get callgraph",
        "Position.symbol": "list symbol",
        "Position.hover": "get hover",
        "Position.definition": "get definition",
        "Position.typeDefinition": "get type_definition",
        "Position.references": "get references",
        "Position.implementations": "get implementations",
        "Position.callers": "get inbound_calls",
        "Position.codeActions": "get code_actions",
        "Position.renameEdits": "get rename_edits",
        "CodeFile.symbols": "list symbol",
        "CodeFile.diagnostics": "get diagnostics",
        "Location.symbol": "list symbol",
        "CodeMatch.symbol": "list symbol",
        "GrepMatch.symbol": "list symbol",
        "AstMatch.symbol": "list symbol",
        "CodeDiagnostic.symbol": "list symbol",
        "FileEdit.symbol": "list symbol",
        "LanguageServer.projects": "detect projects",
        "Project.languageServer": "get lsp_status",
    ]

    /// Fields below a root field that give an object and run no operation:
    /// each `file` edge makes the file from a path, and the other fields give
    /// an object that the resolver of their parent already made.
    private static let operationlessNestedFields = [
        "Symbol.file", "Location.file", "CallEdge.file", "CodeMatch.file", "GrepMatch.file", "AstMatch.file",
        "BlastRadiusFile.file", "CodeDiagnostic.file", "FileEdit.file", "CallEdge.symbol", "CallEdge.location",
        "BlastRadiusFile.symbol", "BlastRadius.files", "BlastRadius.symbols", "Duplicate.a", "Duplicate.b",
        "CodeAction.edits",
    ]

    /// The tool that each mark names: the `code` tool, the one tool of the
    /// package.
    private static let markTool = CodeTool.name

    /// Each marked field, with the tool and the op string of each operation
    /// of its mark, as `<tool>: <op>`. Each field has the operations that it
    /// had before the three hand-written tools went (^jj4qjdh), and each
    /// operation names the tool `code`. A field that runs no operation has an
    /// empty list.
    private static let expectedMarkOperations: [String: [String]] = [
        "AstMatch.symbol": ["\(markTool): list symbol"],
        "CodeDiagnostic.symbol": ["\(markTool): list symbol"],
        "CodeFile.diagnostics": ["\(markTool): get diagnostics"],
        "CodeFile.symbols": ["\(markTool): list symbol"],
        "CodeMatch.symbol": ["\(markTool): list symbol"],
        "FileEdit.symbol": ["\(markTool): list symbol"],
        "GrepMatch.symbol": ["\(markTool): list symbol"],
        "LanguageServer.projects": ["\(markTool): detect projects"],
        "Location.symbol": ["\(markTool): list symbol"],
        "Mutation.rebuildIndex": ["\(markTool): rebuild index", "\(markTool): get status"],
        "Mutation.startLanguageServers": ["\(markTool): start lsp"],
        "Mutation.stopLanguageServers": ["\(markTool): stop lsp"],
        "Position.callers": ["\(markTool): get inbound_calls"],
        "Position.codeActions": ["\(markTool): get code_actions"],
        "Position.definition": ["\(markTool): get definition"],
        "Position.hover": ["\(markTool): get hover"],
        "Position.implementations": ["\(markTool): get implementations"],
        "Position.references": ["\(markTool): get references"],
        "Position.renameEdits": ["\(markTool): get rename_edits"],
        "Position.symbol": ["\(markTool): list symbol"],
        "Position.typeDefinition": ["\(markTool): get type_definition"],
        "Project.languageServer": ["\(markTool): get lsp_status"],
        "Query.blastRadius": ["\(markTool): get blastradius"],
        "Query.cursor": [],
        "Query.definition": ["\(markTool): get definition"],
        "Query.duplicates": ["\(markTool): find duplicates"],
        "Query.file": ["\(markTool): list symbol"],
        "Query.grep": ["\(markTool): grep code"],
        "Query.hover": ["\(markTool): get hover"],
        "Query.languageServers": ["\(markTool): get lsp_status"],
        "Query.position": [],
        "Query.projects": ["\(markTool): detect projects"],
        "Query.queryAst": ["\(markTool): query ast"],
        "Query.searchCode": ["\(markTool): search code"],
        "Query.searchSymbols": ["\(markTool): search symbols"],
        "Query.status": ["\(markTool): get status"],
        "Query.symbol": ["\(markTool): get symbol"],
        "Query.symbols": ["\(markTool): list symbol"],
        "Query.workspaceSymbols": ["\(markTool): search workspace_symbol"],
        "Subscription.changes": [],
        "Symbol.callees": ["\(markTool): get callgraph"],
        "Symbol.callers": ["\(markTool): get callgraph"],
        "Symbol.definition": ["\(markTool): get definition"],
        "Symbol.hover": ["\(markTool): get hover"],
        "Symbol.implementations": ["\(markTool): get implementations"],
        "Symbol.references": ["\(markTool): get references"],
        "Symbol.source": ["\(markTool): get symbol"],
        "Symbol.typeDefinition": ["\(markTool): get type_definition"],
    ]

    /// The coordinate of the root field of the hover of a position.
    private static let hoverCoordinate = "Query.hover"

    // MARK: - Group check

    /// The group check of the `code` group reports no problem, thus no query
    /// field of the group is without a mark.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupCheckReportsNoProblem() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let problems = await GraphQLCatalogGroupConformance.problems(graphGroup: graph.catalogGroup)

            #expect(problems == [])
        }
    }

    // MARK: - The whole set

    /// Each marked field has the operations of its mark that the endpoint
    /// had before the three tools went, each one of the tool `code`, and no
    /// other field has a mark.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func eachMarkHasTheOperationsOfItsFieldOfTheCodeTool() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let marks = Dictionary(
                uniqueKeysWithValues: graph.fieldMarks.coordinates.map { coordinate in
                    (
                        coordinate,
                        (graph.fieldMarks[coordinate]?.operations ?? []).map { operation in
                            "\(operation.tool): \(operation.op)"
                        }
                    )
                })

            #expect(marks == Self.expectedMarkOperations)
        }
    }

    // MARK: - Root fields

    /// Each root field of each root type has a mark: each query, each
    /// mutation and the `changes` feed.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func eachRootFieldHasAMark() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let schema = try buildSchema(source: graph.schema)
            let coordinates = try Self.rootTypes.flatMap { typeName in
                let type = try #require(schema.getType(name: typeName) as? GraphQLObjectType)
                return try type.fields().keys.map { field in "\(typeName).\(field)" }
            }

            #expect(coordinates.filter { coordinate in graph.fieldMarks[coordinate] == nil }.sorted() == [])
        }
    }

    // MARK: - Mutations

    /// The gate lets each mutation of the endpoint run: it does not refuse it
    /// with `UNMARKED_MUTATION`. The call has no viewer, no tool context and
    /// is no child run, so the unknown-caller rule is off: it would refuse each
    /// mutation with `UNKNOWN_CALLER` before the gate reads the marks. The
    /// name hints are the endpoint's own (`CodeContextGraph.nameHints`), as
    /// the direct doors pass them, thus the unknown-caller rule is the one
    /// difference from the gate of a door. The hints shape only the
    /// correction of a document that does not validate, so they cannot make
    /// the gate allow a mutation that it would deny.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: mutationDocuments.keys.sorted())
    func theGateAllowsTheMutation(coordinate: String) async throws {
        let document = try #require(Self.mutationDocuments[coordinate])
        try await CodeContextGraphTests.withGraph { graph, _ in
            let denial = await GraphQLGate.check(
                query: document, variables: [:], operationName: nil, endpoint: graph, schema: graph.gateSchema,
                viewer: nil, checks: [], isChildRun: false, refusesUnknownCaller: false,
                nameHints: CodeContextGraph.nameHints)

            #expect(denial == nil)
        }
    }

    /// The mark of each mutation states, on purpose, that a model (a call
    /// with no viewer) and a child agent run can select it: `personOnly` and
    /// `parentOnly` are `false`, as before 2026-12-09 (D100 (a)).
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: mutationDocuments.keys.sorted())
    func theMutationMarkStatesThatAModelAndAChildRunCanRunIt(coordinate: String) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let mark = try #require(graph.fieldMarks[coordinate])

            #expect(mark.statesCallerRule && !mark.personOnly && !mark.parentOnly)
        }
    }

    /// The mark of each local mutation has `change`, and has neither
    /// `network` nor `send`.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: localMutations)
    func theLocalMutationMarkChangesAndUsesNoNetwork(coordinate: String) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let facts = Self.facts(of: graph.fieldMarks[coordinate])

            #expect(facts.contains(.change) && facts.isDisjoint(with: Self.localForbiddenFacts))
        }
    }

    /// The mark of `startLanguageServers` has `change` and `network`, and
    /// no `send`: the auto install of a missing server runs a package
    /// manager.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theStartMarkChangesAndUsesTheNetwork() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let facts = Self.facts(of: graph.fieldMarks[Self.networkMutation])

            #expect(facts.isSuperset(of: [.change, .network]) && !facts.contains(.send))
        }
    }

    /// `rebuildIndex` has `delete`: the index pass that it waits for drops
    /// the old chunk rows of each file, and the row of a file that is gone.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theRebuildIndexMarkDeletes() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            #expect(Self.facts(of: graph.fieldMarks["Mutation.rebuildIndex"]).contains(.delete))
        }
    }

    // MARK: - Reads

    /// A field that gives content has its read operation.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: contentFields.keys.sorted())
    func theContentFieldHasItsReadOperation(coordinate: String) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let operation = graph.fieldMarks[coordinate]?.operation

            #expect(operation?.op == Self.contentFields[coordinate] && operation?.isReadOnly == true)
        }
    }

    /// A field that walks the call graph of a symbol has the mark of
    /// `get callgraph`, thus the field view sees a field of the group that
    /// runs it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: callGraphFields)
    func theCallGraphFieldRunsTheWalk(coordinate: String) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            #expect(graph.fieldMarks[coordinate]?.operation?.op == Self.callGraphOperation)
        }
    }

    // MARK: - Nested fields

    /// A field below a root field has the mark of the operation that its
    /// resolver runs.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: nestedFields.keys.sorted())
    func theNestedFieldHasTheOperationOfItsResolver(coordinate: String) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            #expect(graph.fieldMarks[coordinate]?.operation?.op == Self.nestedFields[coordinate])
        }
    }

    /// A field below a root field that runs no operation has no mark.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: operationlessNestedFields)
    func theOperationlessNestedFieldHasNoMark(coordinate: String) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            #expect(graph.fieldMarks[coordinate] == nil)
        }
    }

    /// The marked fields below a root field are the fields of
    /// ``nestedFields``: no other nested field has a mark.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theMarkedNestedFieldsAreTheFieldsThatRunAnOperation() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let nested = graph.fieldMarks.coordinates.filter { coordinate in
                !Self.rootTypes.contains { root in coordinate.hasPrefix("\(root).") }
            }

            #expect(nested.sorted() == Self.nestedFields.keys.sorted())
        }
    }

    /// No query field has an action fact: each operation of a query only
    /// reads.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func noQueryFieldHasAnActionFact() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let acting = graph.fieldMarks.coordinates.filter { coordinate in
                coordinate.hasPrefix("Query.") && !Self.facts(of: graph.fieldMarks[coordinate]).isSubset(of: [.read])
            }

            #expect(acting == [])
        }
    }

    // MARK: - The field view

    /// The marks read the field view of each set of operations: a field
    /// whose operation only a tool gives a model (`exposure: .tool`) gets no
    /// mark.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aToolOnlyOperationGivesNoMark() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let operationSet = CodeContextGraph.MarkOperationSet(
                tool: Self.markTool, operations: [AnyOperation(ToolOnlyHoverOperation.self)])

            let marks = CodeContextGraph.marks(of: graph.group(marks: .none), operationSets: [operationSet])

            #expect(marks[Self.hoverCoordinate] == nil)
        }
    }

    // MARK: - Helpers

    /// Gives the facts of each operation of a mark.
    ///
    /// - Parameter mark: The mark, or `nil`.
    /// - Returns: The facts, empty for no mark.
    private static func facts(of mark: GraphQLFieldMark?) -> Set<OperationFact> {
        Set((mark?.operations ?? []).flatMap(\.facts))
    }
}
