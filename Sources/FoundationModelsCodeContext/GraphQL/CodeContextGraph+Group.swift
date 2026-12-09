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

    /// The root mutation fields of the endpoint, each with the same name in
    /// the group.
    static let extraMutationFields = ["startLanguageServers", "stopLanguageServers", "rebuildIndex"]

    /// The operations of each field of the group that runs an operation of a
    /// tool, by the name of the field in the group: the op string of each
    /// operation whose engine call the resolver of the field makes, the main
    /// operation first. `rebuildIndex` also gives the status of the index
    /// after the pass, through `get status`. A field with no entry here runs
    /// no operation: `cursor`, the feed `codeChanged`, and `position`, which
    /// only finds the column of a position and leaves each navigation call to
    /// a field below it.
    static let markOperations: [String: [String]] = [
        GraphQLCatalogGroup.Standard.search: [SearchSymbolOperation.opString],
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

    /// The texts of `CodeQuery`, `CodeMutation` and the root field `code`.
    ///
    /// The group states them, because the texts that Extras generates for a
    /// group with no noun say that its mutations change the code, and no
    /// mutation of this group changes a file.
    static let groupDescriptions = GraphQLCatalogGroup.Descriptions(
        queryType: "The reads of the code of the session folder: the search of the symbols, the symbols and the "
            + "outline of a file, a position with its navigation edges, the search of the code, grep, near copies, "
            + "tree-sitter queries, the blast radius of a change, the projects, the state of the index and of the "
            + "language servers, and the cursor of the changes. The total of search is a number for each request.",
        mutationType: "The control of the index and of the language servers of the session folder: start and stop "
            + "the language servers, and rebuild the index. No mutation changes a file.",
        field: "The code of the session folder as a graph: its files, symbols and positions, from the index and "
            + "the language servers.")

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
        "File.diagnostics": GetDiagnosticsOperation.opString,
        "Position.codeActions": GetCodeActionsOperation.opString,
        "Position.renameEdits": GetRenameEditsOperation.opString,
    ]

    /// The tools whose operations do the work of the fields, each with the
    /// descriptors of its operations, which hold the declared facts.
    private static let markTools: [(name: String, descriptors: [OperationDescriptor])] = [
        (CodeSearchTool.name, OperationDescriptor.descriptors(of: CodeSearchTool.operations())),
        (CodeNavigationTool.name, OperationDescriptor.descriptors(of: CodeNavigationTool.operations())),
        (CodeIndexTool.name, OperationDescriptor.descriptors(of: CodeIndexTool.operations())),
    ]

    /// Gives the marks of the endpoint and of its group: the marks that the
    /// group derives from the operations of the three tools
    /// (`GraphQLCatalogGroup.derivedFieldMarks(toolName:descriptors:operations:)`),
    /// a mark with no operation for each field of ``unmarkedReadFields``, and
    /// the mark of each field of ``contentFieldOperations``.
    ///
    /// - Parameter group: The group of the endpoint with no marks.
    /// - Returns: The marks.
    static func marks(of group: GraphQLCatalogGroup) -> GraphQLFieldMarks {
        let derived = markTools.reduce(into: [String: GraphQLFieldMark]()) { marks, tool in
            marks.merge(
                group.derivedFieldMarks(toolName: tool.name, descriptors: tool.descriptors, operations: markOperations)
            ) { first, _ in first }
        }
        let reads = unmarkedReadFields.map { field in ("\(queryRoot).\(field)", GraphQLFieldMark()) }
        return GraphQLFieldMarks(
            derived.merging(reads) { derived, _ in derived }.merging(contentMarks()) { derived, _ in derived })
    }

    /// Gives the mark of each field of ``contentFieldOperations``: its
    /// operation, from the tool that declares it.
    ///
    /// - Returns: The marks, by the coordinate of the field.
    private static func contentMarks() -> [String: GraphQLFieldMark] {
        contentFieldOperations.compactMapValues { opString in
            markTools.lazy.compactMap { tool in
                tool.descriptors.first { descriptor in descriptor.opString == opString }.map { descriptor in
                    GraphQLFieldOperation(tool: tool.name, descriptor: descriptor)
                }
            }.first.map { operation in GraphQLFieldMark(operations: [operation]) }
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

    /// The group `code` of this endpoint, with some marks.
    ///
    /// The group is a graph with changes. It gives this endpoint for each
    /// session: a host maps the `sessionFolder` group to the endpoint of the
    /// folder of a session with `with(endpoint:)`.
    ///
    /// - Parameter marks: The marks of the group.
    /// - Returns: The group.
    func group(marks: GraphQLFieldMarks) -> GraphQLCatalogGroup {
        let sameName = { (names: [String]) in Dictionary(uniqueKeysWithValues: names.map { name in (name, name) }) }
        return GraphQLCatalogGroup(
            name: Self.groupName,
            owner: Self.groupOwner,
            scope: scope,
            form: .graph,
            sdl: schema,
            standardFields: GraphQLCatalogGroup.Fields(query: [
                GraphQLCatalogGroup.Standard.search: Self.searchField,
                GraphQLCatalogGroup.Standard.cursor: GraphQLCatalogGroup.Standard.cursor,
            ]),
            extraFields: GraphQLCatalogGroup.Fields(
                query: sameName(Self.extraQueryFields), mutation: sameName(Self.extraMutationFields)),
            feeds: GraphQLCatalogGroup.feeds(ofGroup: Self.groupName),
            fieldMarks: marks,
            descriptions: Self.groupDescriptions,
            countedFilters: Self.countedFilters,
            endpoint: { [self] _ in self })
    }
}
