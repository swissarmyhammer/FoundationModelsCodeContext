import FoundationModelsExtras
import Operations

/// The `codeContext` endpoint as the `.graph` group `code` of the unified
/// GraphQL namespace (Extras `docs/SHARED-SURFACES.md`), and the marks of its
/// root fields.
///
/// The group has the standard search `search` (the root field
/// `searchSymbols`), the standard `cursor` and the feed `codeChanged` (the
/// root field `changes`). Each other root field of the endpoint is a field of
/// the group with the same name.
extension CodeContextGraph {
    /// The name of the group.
    static let groupName = "code"

    /// The Swift package that gives the group.
    static let groupOwner = "FoundationModelsCodeContext"

    /// The root field of the standard search of the group.
    static let searchField = "searchSymbols"

    /// The root query fields of the endpoint that are not standard, each with
    /// the same name in the group.
    static let extraQueryFields = [
        "hover", "definition", "symbols", "file", "symbol", "position", "searchCode", "workspaceSymbols", "grep",
        "duplicates", "queryAst", "blastRadius", "projects", "status", "languageServers",
    ]

    /// Who can run a mutation field of the group: the two words that the
    /// mark of the mutation states (`GraphQLFieldMark.personOnly` and
    /// `GraphQLFieldMark.parentOnly`).
    struct MutationCallers {
        /// `true` when only a person can run the mutation: a call with no
        /// viewer (a model) cannot.
        let personOnly: Bool

        /// `true` when a child agent run cannot run the mutation: only a
        /// person and a root session can.
        let parentOnly: Bool
    }

    /// A set of operations whose descriptors give marks, with the tool name
    /// that the mark of each of them names.
    struct MarkOperationSet: Sendable {
        /// The tool name that the mark of each operation of the set names.
        let tool: String

        /// The operations of the set.
        let operations: [AnyOperation<CodeContextToolContext>]

        /// The field view of the set: the tool name, and the descriptor of
        /// each operation of the set that states the exposure `.graphQL` or
        /// `.both`, with the declared facts. The descriptors need no tool and
        /// no context (`OperationDescriptor.descriptors(of:)`).
        var fieldView: (name: String, descriptors: [OperationDescriptor]) {
            (tool, OperationDescriptor.descriptors(of: operations).filter(\.exposure.includesGraphQL))
        }
    }

    /// Who can run each root mutation field of the endpoint, by its name in
    /// the group. Each value states what the door allowed before 2026-12-09
    /// and narrows nothing (the coordinator's rule of 2026-12-09 for the
    /// marks of a mutation; TestudoApp `features/decisions.md` D100 (a): the
    /// agent can do each thing that the user can do).
    static let mutationCallers = [
        // As before 2026-12-09: a model and a child run could run it; D100 (a).
        "startLanguageServers": MutationCallers(personOnly: false, parentOnly: false),
        // As before 2026-12-09: a model and a child run could run it; D100 (a).
        "stopLanguageServers": MutationCallers(personOnly: false, parentOnly: false),
        // As before 2026-12-09: a model and a child run could run it; D100 (a).
        "rebuildIndex": MutationCallers(personOnly: false, parentOnly: false),
    ]

    /// The root mutation fields of the endpoint, each with the same name in
    /// the group: each field of ``mutationCallers``, thus each mutation
    /// states who can run it.
    static let extraMutationFields = mutationCallers.keys.sorted()

    /// The mutation fields of the group that only a person can run, from
    /// ``mutationCallers``.
    static let personOnlyMutations = mutations(where: \.personOnly)

    /// The mutation fields of the group that a child agent run cannot run,
    /// from ``mutationCallers``.
    static let parentOnlyMutations = mutations(where: \.parentOnly)

    /// The mutation fields of ``mutationCallers`` whose callers state `true`
    /// for one word of the mark.
    ///
    /// - Parameter flag: The word of ``MutationCallers`` to read:
    ///   `\.personOnly` or `\.parentOnly`.
    /// - Returns: The name in the group of each mutation whose word is `true`.
    private static func mutations(where flag: KeyPath<MutationCallers, Bool>) -> Set<String> {
        Set(mutationCallers.filter { _, callers in callers[keyPath: flag] }.keys)
    }

    /// The operations of each field of the group that runs an operation of a
    /// tool, by the name of the field in the group: the op string of each
    /// operation whose engine call the resolver of the field makes, the main
    /// operation first. `rebuildIndex` also gives the status of the index
    /// after the pass, through `get status`. A field with no entry here runs
    /// no operation: `cursor`, the feed `codeChanged`, and `position`, which
    /// only finds the column of a position and leaves each navigation call to
    /// a field below it.
    static let markOperations: [String: [String]] = [
        GraphQLCatalogGroup.Standard.search: [SearchSymbolsOperation.opString],
        "hover": [GetHoverOperation.opString],
        "definition": [GetDefinitionOperation.opString],
        "symbols": [ListSymbolOperation.opString],
        "file": [ListSymbolOperation.opString],
        "symbol": [GetSymbolOperation.opString],
        "searchCode": [SearchCodeOperation.opString],
        "workspaceSymbols": [SearchWorkspaceSymbolOperation.opString],
        "grep": [GrepCodeOperation.opString],
        "duplicates": [FindDuplicatesOperation.opString],
        "queryAst": [QueryAstOperation.opString],
        "blastRadius": [GetBlastradiusOperation.opString],
        "projects": [DetectProjectsOperation.opString],
        "status": [GetStatusOperation.opString],
        "languageServers": [GetLspStatusOperation.opString],
        "startLanguageServers": [StartLspOperation.opString],
        "stopLanguageServers": [StopLspOperation.opString],
        "rebuildIndex": [RebuildIndexOperation.opString, GetStatusOperation.opString],
    ]

    /// The counted filters of the group: the empty filter, which states each
    /// request. The `total` of the standard search `searchSymbols` is the
    /// count of the matches of the one search of the registry
    /// (`SearchPage.total`), which is always a number, with each filter key:
    /// `name`, `qualifiedName`, `kind` and `path`.
    static let countedFilters = [""]

    /// The root query fields that run no operation of a tool, and thus get a
    /// mark with no operation: `position` (see ``markOperations``).
    static let unmarkedReadFields = ["position"]

    /// The name of the root query type, the start of the coordinate of a
    /// root query field.
    private static let queryRoot = "Query"

    /// The fields below a root field that give content and run an operation
    /// of their own, each as `Type.field`, with the op string of the
    /// operation: the source text of a symbol, the diagnostics of a file, and
    /// the code actions and the rename edits of a position, which any root
    /// field can reach. Each operation only reads: `get rename_edits` gives
    /// the edits and writes no file.
    static let contentFieldOperations = [
        "Symbol.source": GetSymbolOperation.opString,
        "CodeFile.diagnostics": GetDiagnosticsOperation.opString,
        "Position.codeActions": GetCodeActionsOperation.opString,
        "Position.renameEdits": GetRenameEditsOperation.opString,
    ]

    /// The types whose objects have the navigation edges of
    /// ``sharedNavigationOperations``: a `Symbol` runs each one at the
    /// position of its name, and a `Position` at itself.
    private static let navigatingTypes = ["Symbol", "Position"]

    /// The navigation edges that `Symbol` and `Position` share, by the name
    /// of the field, with the op string of the operation that the resolver
    /// of the edge runs.
    private static let sharedNavigationOperations = [
        "hover": GetHoverOperation.opString,
        "definition": GetDefinitionOperation.opString,
        "typeDefinition": GetTypeDefinitionOperation.opString,
        "references": GetReferencesOperation.opString,
        "implementations": GetImplementationsOperation.opString,
    ]

    /// The navigation edges of one type only, each as `Type.field`, with the
    /// op string of the operation: `callers` and `callees` of a symbol run
    /// `get callgraph` at each depth, the first hop included, and
    /// `Position.callers` gives only the first hop, through
    /// `get inbound_calls`. Each then reads the outline of the file of each
    /// symbol that it reached, and the mark states the main operation.
    private static let callFieldOperations = [
        "Symbol.callers": GetCallgraphOperation.opString,
        "Symbol.callees": GetCallgraphOperation.opString,
        "Position.callers": GetInboundCallsOperation.opString,
    ]

    /// The fields below a root field that navigate from a symbol or a
    /// position, each as `Type.field`, with the op string of the operation
    /// that the resolver of the field runs: each edge of
    /// ``sharedNavigationOperations`` on each type of ``navigatingTypes``,
    /// and each edge of ``callFieldOperations``.
    static let navigationFieldOperations = Dictionary(
        uniqueKeysWithValues: navigatingTypes.flatMap { type in
            sharedNavigationOperations.map { field, opString in ("\(type).\(field)", opString) }
        }
    ).merging(callFieldOperations) { shared, _ in shared }

    /// The fields below a root field that read the outline of a file through
    /// `list symbol`, each as `Type.field`: the outline of a file, and the
    /// `symbol` edge of a position and of each place, which gives the
    /// narrowest symbol of the outline that holds the place.
    static let outlineFields = [
        "CodeFile.symbols", "Position.symbol", "Location.symbol", "CodeMatch.symbol", "GrepMatch.symbol",
        "AstMatch.symbol", "CodeDiagnostic.symbol", "FileEdit.symbol",
    ]

    /// The fields below a root field that join the language servers and the
    /// projects, each as `Type.field`, with the op string of the operation:
    /// the projects of a server come from `detect projects`, and the server
    /// of a project from `get lsp_status`.
    static let managementFieldOperations = [
        "LanguageServer.projects": DetectProjectsOperation.opString,
        "Project.languageServer": GetLspStatusOperation.opString,
    ]

    /// The fields below a root field that run an operation of their own,
    /// each as `Type.field`, with the op string of the operation: each field
    /// of ``contentFieldOperations``, of ``navigationFieldOperations``, of
    /// ``outlineFields`` and of ``managementFieldOperations``. Each other
    /// field below a root field runs no operation: a `file` edge makes the
    /// file from a path, and the other edges give an object that the
    /// resolver of their parent already made.
    static let nestedFieldOperations = [
        contentFieldOperations,
        navigationFieldOperations,
        Dictionary(uniqueKeysWithValues: outlineFields.map { field in (field, ListSymbolOperation.opString) }),
        managementFieldOperations,
    ].reduce(into: [String: String]()) { operations, table in
        operations.merge(table) { first, _ in first }
    }

    /// The operations whose descriptors give the marks of the fields: the
    /// search operations (`Tools/Search/`), the navigation operations
    /// (`Tools/Navigation/`) and the index operations (`Tools/Index/`). The
    /// mark of each one names the tool `code` (``CodeTool``), the one tool of
    /// the package: it gives a model `search code`, `search symbols` and
    /// `detect projects`, and each other operation is only a field of the
    /// group.
    static let markOperationSets = [
        MarkOperationSet(
            tool: CodeTool.name,
            operations: [
                AnyOperation(GetSymbolOperation.self),
                AnyOperation(SearchSymbolsOperation.self),
                AnyOperation(ListSymbolOperation.self),
                AnyOperation(GetCallgraphOperation.self),
                AnyOperation(GetBlastradiusOperation.self),
                AnyOperation(GrepCodeOperation.self),
                AnyOperation(SearchCodeOperation.self),
                AnyOperation(FindDuplicatesOperation.self),
                AnyOperation(QueryAstOperation.self),
            ]),
        MarkOperationSet(
            tool: CodeTool.name,
            operations: [
                AnyOperation(GetDefinitionOperation.self),
                AnyOperation(GetTypeDefinitionOperation.self),
                AnyOperation(GetHoverOperation.self),
                AnyOperation(GetReferencesOperation.self),
                AnyOperation(GetImplementationsOperation.self),
                AnyOperation(GetCodeActionsOperation.self),
                AnyOperation(GetRenameEditsOperation.self),
                AnyOperation(GetInboundCallsOperation.self),
                AnyOperation(SearchWorkspaceSymbolOperation.self),
                AnyOperation(GetDiagnosticsOperation.self),
            ]),
        MarkOperationSet(
            tool: CodeTool.name,
            operations: [
                AnyOperation(GetStatusOperation.self),
                AnyOperation(GetLspStatusOperation.self),
                AnyOperation(StopLspOperation.self),
                AnyOperation(StartLspOperation.self),
                AnyOperation(RebuildIndexOperation.self),
                AnyOperation(DetectProjectsOperation.self),
            ]),
    ]

    /// Gives the marks of the endpoint and of its group with no context and
    /// no endpoint: the marks of the field views of ``markOperationSets``
    /// (``marks(of:operationSets:)``). The init of the endpoint and
    /// ``schemaParts()`` both read them, so a live endpoint and the
    /// schema-only group give the same marks.
    ///
    /// - Returns: The marks.
    static func derivedFieldMarks() -> GraphQLFieldMarks {
        // The derivation reads only the fields and the feeds of the group: never its SDL and never its endpoint. A
        // caller derives the marks before an endpoint exists, so this group has no endpoint to give and no SDL.
        let group = group(marks: .none, sdl: "") { _ in
            preconditionFailure("The group of the derivation of the field marks gives no endpoint.")
        }
        return marks(of: group, operationSets: markOperationSets)
    }

    /// Gives the marks of the endpoint and of its group from the field view
    /// of each set of operations: the marks that the group derives from the
    /// operations of the field views
    /// (`GraphQLCatalogGroup.derivedFieldMarks(toolName:descriptors:operations:selections:personOnly:parentOnly:)`),
    /// whose mark of each mutation states who can run it
    /// (``personOnlyMutations``, ``parentOnlyMutations``), a mark with no operation for each field of ``unmarkedReadFields``, and
    /// the mark of each field of ``nestedFieldOperations``. An operation
    /// with the exposure `.tool` is in no field view, thus its field gets no
    /// mark from it.
    ///
    /// - Parameters:
    ///   - group: The group of the endpoint with no marks.
    ///   - operationSets: The operations that do the work of the fields, by
    ///     the tool name of their marks (``markOperationSets``).
    /// - Returns: The marks.
    static func marks(of group: GraphQLCatalogGroup, operationSets: [MarkOperationSet]) -> GraphQLFieldMarks {
        let fieldViews = operationSets.map(\.fieldView)
        let derived = fieldViews.reduce(into: [String: GraphQLFieldMark]()) { marks, view in
            marks.merge(
                group.derivedFieldMarks(
                    toolName: view.name, descriptors: view.descriptors, operations: markOperations,
                    personOnly: personOnlyMutations, parentOnly: parentOnlyMutations)
            ) { first, _ in first }
        }
        let reads = unmarkedReadFields.map { field in ("\(queryRoot).\(field)", GraphQLFieldMark()) }
        return GraphQLFieldMarks(
            derived.merging(reads) { derived, _ in derived }.merging(nestedMarks(of: fieldViews)) { derived, _ in
                derived
            })
    }

    /// Gives the mark of each field of ``nestedFieldOperations``: its
    /// operation, from the field view of the set that holds it. A nested
    /// field is no root mutation, thus its mark is a query mark, which a
    /// model and a child run can select.
    ///
    /// - Parameter fieldViews: The tool name and the field view of each set
    ///   of operations.
    /// - Returns: The marks, by the coordinate of the field.
    private static func nestedMarks(
        of fieldViews: [(name: String, descriptors: [OperationDescriptor])]
    ) -> [String: GraphQLFieldMark] {
        nestedFieldOperations.compactMapValues { opString in
            fieldViews.lazy.compactMap { view in
                view.descriptors.first { descriptor in descriptor.opString == opString }.map { descriptor in
                    GraphQLFieldOperation(tool: view.name, descriptor: descriptor)
                }
            }.first.map { operation in GraphQLFieldMark.query(operations: [operation]) }
        }
    }

    /// The group `code` of the unified GraphQL namespace of a host, with the
    /// marks of this endpoint (``fieldMarks``).
    ///
    /// Each field of the group delegates to a root field of this endpoint
    /// with the same name, and `search` delegates to `searchSymbols`, thus
    /// the endpoint, its resolvers and its golden SDL do not change. A host
    /// composes the group, and maps a session to the endpoint of its folder
    /// with `GraphQLCatalogGroup.with(endpoint:)`.
    public var catalogGroup: GraphQLCatalogGroup {
        group(marks: fieldMarks)
    }

    /// The group `code` with no `CodeContext`: the same schema text, marks,
    /// fields, feeds and name hints as ``catalogGroup``, for a host that
    /// composes its one schema before a session exists.
    ///
    /// It opens no index and no store, starts no task, no language server
    /// and no watcher, and reads no file (``schemaParts()``). Its endpoint
    /// is a `SchemaOnlyGraphQLEndpoint`, which gives the schema, in SDL and
    /// as built in Swift (`executableSchema`, which the gate of a host reads),
    /// and refuses each call with `STORE_NOT_BOUND`: the host binds the
    /// endpoint of the folder of a session at the call with
    /// `GraphQLCatalogGroup.with(endpoint:)`.
    ///
    /// - Returns: The group.
    /// - Throws: An error of the schema builder.
    public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup {
        let parts = try schemaParts()
        let endpoint = SchemaOnlyGraphQLEndpoint(
            name: parts.name, version: parts.version, scope: parts.scope, schema: parts.schema,
            executableSchema: parts.executableSchema, fieldMarks: parts.fieldMarks, nameHints: parts.nameHints)
        return parts.group { _ in endpoint }
    }

    /// The group `code` of this endpoint, with some marks.
    ///
    /// - Parameter marks: The marks of the group.
    /// - Returns: The group, which gives this endpoint for each session.
    func group(marks: GraphQLFieldMarks) -> GraphQLCatalogGroup {
        Self.group(marks: marks, sdl: schema) { [self] _ in self }
    }

    /// Makes the group `code` of an endpoint `codeContext`.
    ///
    /// The group is a graph with changes. Each value of the group but its
    /// endpoint is static, thus a caller with no context makes the same
    /// group (``schemaParts()``). A host maps the `sessionFolder` group to
    /// the endpoint of the folder of a session with `with(endpoint:)`.
    ///
    /// - Parameters:
    ///   - marks: The marks of the group.
    ///   - sdl: The SDL of the endpoint.
    ///   - endpoint: Gives the endpoint of the group for the id of a session,
    ///     or for `nil`.
    /// - Returns: The group.
    static func group(
        marks: GraphQLFieldMarks, sdl: String, endpoint: @escaping @Sendable (String?) -> any GraphQLEndpoint
    ) -> GraphQLCatalogGroup {
        let sameName = { (names: [String]) in Dictionary(uniqueKeysWithValues: names.map { name in (name, name) }) }
        return GraphQLCatalogGroup(
            name: groupName,
            owner: groupOwner,
            scope: endpointScope,
            form: .graph,
            sdl: sdl,
            standardFields: GraphQLCatalogGroup.Fields(query: [
                GraphQLCatalogGroup.Standard.search: searchField,
                GraphQLCatalogGroup.Standard.cursor: GraphQLCatalogGroup.Standard.cursor,
            ]),
            extraFields: GraphQLCatalogGroup.Fields(
                query: sameName(extraQueryFields), mutation: sameName(extraMutationFields)),
            nameHints: nameHints,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: groupName),
            fieldMarks: marks,
            countedFilters: countedFilters,
            endpoint: endpoint)
    }
}
