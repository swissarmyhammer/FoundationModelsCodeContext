import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests of the schema-only form of the group `code`
/// (`CodeContextGraph.schemaOnlyGroup()`) and of the parts it is built from
/// (`CodeContextGraph.schemaParts()`): the schema, the marks, the name hints,
/// the fields and the feeds of the group, with no `CodeContext`. A host
/// composes its one schema from them before a session exists.
struct CodeContextGraphSchemaPartsTests {
    // MARK: - Constants

    /// The golden file of the schema of the endpoint.
    private static let goldenFile = PackagePaths.testGoldens.appending(path: "codeContext.graphql")

    /// A document that the schema-only endpoint refuses.
    private static let symbolDocument = "{ symbol(name: \"Greeter\") { total } }"

    // MARK: - With no context

    /// The schema parts need no context, no folder and no index: the schema
    /// of the parts is the golden schema of the endpoint.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func thePartsNeedNoContext() throws {
        let parts = try CodeContextGraph.schemaParts()

        #expect(GraphQLSchemaGolden.problems(of: parts.schema, against: Self.goldenFile).isEmpty)
    }

    /// The endpoint of the schema-only group refuses a call with
    /// `STORE_NOT_BOUND`: the host binds the endpoint of a folder at the
    /// call.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theSchemaOnlyEndpointRefusesACall() async throws {
        let endpoint = try CodeContextGraph.schemaOnlyGroup().endpoint(nil)

        let response = try await endpoint.execute(
            query: Self.symbolDocument, variables: [:], operationName: nil, viewer: nil)

        #expect(try CodeContextGraphTests.codes(of: response) == [SchemaOnlyGraphQLEndpoint.StoreNotBound.code])
    }

    // MARK: - The live endpoint

    /// The schema-only group is the `catalogGroup` of a live endpoint: each
    /// value that a host composes, and its endpoint gives the same schema,
    /// marks and hints with no session.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theSchemaOnlyGroupIsTheGroupOfTheEndpoint() async throws {
        let schemaOnly = try CodeContextGraph.schemaOnlyGroup()

        try await CodeContextGraphTests.withGraph { graph, _ in
            let problems = await GraphQLSchemaOnlyGroupCheck.problems(
                schemaOnly: schemaOnly, live: graph.catalogGroup, liveEndpointNameHints: graph.nameHints)
            #expect(problems == [])
        }
    }

    /// The marks of the parts are the marks that the field views of the
    /// three tools over a live context give.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theMarksAreTheMarksOfTheTools() async throws {
        let parts = try CodeContextGraph.schemaParts()

        try await CodeContextGraphTests.withGraph { graph, context in
            let toolContext = CodeContextToolContext(operating: context)
            let tools: [any OperationDescribing] = [
                try CodeSearchTool.make(context: toolContext),
                try CodeNavigationTool.make(context: toolContext),
                try CodeIndexTool.make(context: toolContext),
            ]

            #expect(parts.fieldMarks == CodeContextGraph.marks(of: graph.group(marks: .none), tools: tools))
        }
    }

    /// The name, the version and the scope of the schema-only endpoint are
    /// those of a live endpoint.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theDescriptionIsTheDescriptionOfTheEndpoint() async throws {
        let endpoint = try CodeContextGraph.schemaOnlyGroup().endpoint(nil)

        try await CodeContextGraphTests.withGraph { graph, _ in
            #expect(
                [endpoint.name, endpoint.version, endpoint.scope.rawValue]
                    == [graph.name, graph.version, graph.scope.rawValue])
        }
    }
}
