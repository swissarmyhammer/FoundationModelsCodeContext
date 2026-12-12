import FoundationModelsExtras

/// The `codeContext` endpoint as the `.graph` group `code` of the unified
/// GraphQL namespace (Extras `docs/SHARED-SURFACES.md`).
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
        "findDuplicates", "queryAst", "blastRadius", "projects", "status", "lspStatus",
    ]

    /// The root mutation fields of the endpoint, each with the same name in
    /// the group.
    static let extraMutationFields = ["rebuildIndex", "startLsp", "stopLsp"]

    /// The noun of the standard search of the group: the symbols that `search`
    /// (the root field `searchSymbols`) finds, and that the operation
    /// `search symbols` of the tool finds.
    static let searchNoun = NounAliasTable(singular: "symbol", plural: "symbols")

    /// The fields of the group that are the operations of the `code` tool
    /// beside `search symbols`: the root field `searchCode` runs
    /// `search code`, and `projects` runs `detect projects`.
    static let modelOperationFields = [
        GraphQLCatalogGroup.ExtraField(root: .query, packageField: "searchCode", verb: "search", noun: "code"),
        GraphQLCatalogGroup.ExtraField(root: .query, packageField: "projects", verb: "detect", noun: "projects"),
    ]

    /// The counted filters of the group: the empty filter, which states each
    /// request. The `total` of the standard search `searchSymbols` is the
    /// count of the matches of the one search of the registry
    /// (`SearchPage.total`), which is always a number, with each filter key:
    /// `name`, `qualifiedName`, `kind` and `path`.
    static let countedFilters = [""]

    /// The group `code` of the unified GraphQL namespace of a host.
    ///
    /// Each field of the group delegates to a root field of this endpoint
    /// with the same name, and `search` delegates to `searchSymbols`, thus
    /// the endpoint, its resolvers and its golden SDL do not change. A host
    /// composes the group, and maps a session to the endpoint of its folder
    /// with `GraphQLCatalogGroup.with(endpoint:)`.
    public var catalogGroup: GraphQLCatalogGroup {
        Self.group(sdl: schema) { [self] _ in self }
    }

    /// The group `code` with no `CodeContext`: the same schema text, fields,
    /// feeds and name hints as ``catalogGroup``, for a host that composes its
    /// one schema before a session exists.
    ///
    /// It opens no index and no store, starts no task, no language server
    /// and no watcher, and reads no file (``schemaParts()``). Its endpoint
    /// is a `SchemaOnlyGraphQLEndpoint`, which gives the schema in SDL and
    /// refuses each call with `STORE_NOT_BOUND`: the host binds the
    /// endpoint of the folder of a session at the call with
    /// `GraphQLCatalogGroup.with(endpoint:)`.
    ///
    /// - Returns: The group.
    /// - Throws: An error of the schema builder.
    public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup {
        let parts = try schemaParts()
        let endpoint = SchemaOnlyGraphQLEndpoint(
            name: parts.name, version: parts.version, scope: parts.scope, schema: parts.schema,
            nameHints: parts.nameHints)
        return parts.group { _ in endpoint }
    }

    /// Makes the group `code` of an endpoint `codeContext`.
    ///
    /// The group is a graph with changes. Each value of the group but its
    /// endpoint is static, thus a caller with no context makes the same
    /// group (``schemaParts()``). A host maps the `sessionFolder` group to
    /// the endpoint of the folder of a session with `with(endpoint:)`.
    ///
    /// - Parameters:
    ///   - sdl: The SDL of the endpoint.
    ///   - endpoint: Gives the endpoint of the group for the id of a session,
    ///     or for `nil`.
    /// - Returns: The group.
    static func group(sdl: String, endpoint: @escaping @Sendable (String?) -> any GraphQLEndpoint) -> GraphQLCatalogGroup {
        let sameName = { (names: [String]) in Dictionary(uniqueKeysWithValues: names.map { name in (name, name) }) }
        return GraphQLCatalogGroup(
            name: groupName,
            owner: groupOwner,
            noun: searchNoun,
            scope: endpointScope,
            form: .graph,
            sdl: sdl,
            standardFields: GraphQLCatalogGroup.Fields(query: [
                GraphQLCatalogGroup.Standard.search: searchField,
                GraphQLCatalogGroup.Standard.cursor: GraphQLCatalogGroup.Standard.cursor,
            ]),
            extraFields: GraphQLCatalogGroup.Fields(
                query: sameName(extraQueryFields), mutation: sameName(extraMutationFields)),
            declaredExtraFields: modelOperationFields,
            nameHints: nameHints,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: groupName),
            countedFilters: countedFilters,
            endpoint: endpoint)
    }
}
