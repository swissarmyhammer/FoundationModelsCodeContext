import FoundationModelsExtras
import GraphQL

/// The parts of the `codeContext` endpoint and of its group `code` that need
/// no `CodeContext`: the name, the version, the scope, the schema, the marks
/// and the name hints of the endpoint, and the group over an endpoint of the
/// caller (``group(endpoint:)``), with its fields and its feeds.
///
/// A host composes its one schema from them before a session exists, thus
/// they open no index and no store, start no task, no language server and no
/// watcher, and read no file. Each part is the same part of a live
/// `CodeContextGraph(context:)` and of its `catalogGroup`.
struct CodeContextGraphSchemaParts: Sendable {
    /// The name of the endpoint.
    let name: String

    /// The version of the schema.
    let version: String

    /// The scope of the endpoint: the folder of a session.
    let scope: GraphQLEndpointScope

    /// The schema of the endpoint in SDL.
    let schema: String

    /// The schema of the endpoint as built in Swift, from which ``schema`` is
    /// printed. The gate of a host reads it, because the SDL does not hold
    /// each default of it.
    let executableSchema: GraphQLSchema

    /// The marks of the root fields and of the fields below them.
    let fieldMarks: GraphQLFieldMarks

    /// The name hints of the endpoint and of its group.
    let nameHints: [String: String]

    /// Makes the group `code` of these parts, with an endpoint of the caller.
    ///
    /// - Parameter endpoint: Gives the endpoint of the group for the id of a
    ///   session, or for `nil`.
    /// - Returns: The group: the same as the `catalogGroup` of a live
    ///   endpoint, but its endpoint.
    func group(endpoint: @escaping @Sendable (String?) -> any GraphQLEndpoint) -> GraphQLCatalogGroup {
        CodeContextGraph.group(marks: fieldMarks, sdl: schema, endpoint: endpoint)
    }
}

extension CodeContextGraph {
    /// Gives the parts of the endpoint and of its group that need no
    /// `CodeContext` (``CodeContextGraphSchemaParts``).
    ///
    /// - Returns: The parts.
    /// - Throws: An error of the schema builder.
    static func schemaParts() throws -> CodeContextGraphSchemaParts {
        let executableSchema = try CodeContextGraphAPI.makeSchema().schema
        return CodeContextGraphSchemaParts(
            name: endpointName, version: schemaVersion, scope: endpointScope,
            schema: printSchema(schema: executableSchema), executableSchema: executableSchema,
            fieldMarks: derivedFieldMarks(), nameHints: nameHints)
    }
}
