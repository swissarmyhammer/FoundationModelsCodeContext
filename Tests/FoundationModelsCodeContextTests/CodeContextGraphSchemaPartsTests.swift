import FoundationModelsExtras
import GraphQL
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

    /// The scalars that GraphQL itself defines for an input. Each other
    /// scalar is a custom scalar.
    private static let standardScalars: Set<String> = ["String", "Int", "Float", "Boolean"]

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

    // MARK: - The schema of the gate

    /// The schema-only endpoint gives the gate a schema that is built in
    /// Swift: its definitions have no AST node, which a definition of a
    /// schema from `buildSchema(source:)` has, and which the gate reads as
    /// SDL.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theSchemaOnlyEndpointGivesASchemaBuiltInSwift() throws {
        let endpoint = try CodeContextGraph.schemaOnlyGroup().endpoint(nil)

        let query = try #require(endpoint.executableSchema?.queryType)

        #expect(query.astNode == nil)
    }

    /// No call can leave out an optional input of a custom scalar type, the
    /// one input that a gate refuses on a schema from SDL: no argument and no
    /// input field of the schema has such a type. When this test fails, add a
    /// test that a call that leaves out the new input passes the gate,
    /// through the schema-only endpoint and the live one.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func noInputOfTheSchemaHasACustomScalarType() throws {
        let endpoint = try CodeContextGraph.schemaOnlyGroup().endpoint(nil)
        let schema = try #require(endpoint.executableSchema)

        let inputs = try Self.inputTypes(of: schema)

        #expect(
            inputs.filter { _, type in type is GraphQLScalarType && !Self.standardScalars.contains(type.name) }
                .keys.sorted() == [])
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

    /// The marks of the parts are the marks that the operation sets of the
    /// marks (`CodeContextGraph.markOperationSets`) give over the group of a
    /// live endpoint, with its SDL and its endpoint.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theMarksAreTheMarksOfTheOperationSetsOverALiveGroup() async throws {
        let parts = try CodeContextGraph.schemaParts()

        try await CodeContextGraphTests.withGraph { graph, _ in
            #expect(
                parts.fieldMarks
                    == CodeContextGraph.marks(
                        of: graph.group(marks: .none), operationSets: CodeContextGraph.markOperationSets))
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

    // MARK: - Helpers

    /// Gives the named type of each argument and of each input field of a
    /// schema.
    ///
    /// - Parameter schema: The schema.
    /// - Returns: The named type of each input, by its coordinate:
    ///   `Type.field(argument:)` or `Input.field`.
    /// - Throws: An error of a field thunk of the schema.
    private static func inputTypes(of schema: GraphQLSchema) throws -> [String: any GraphQLNamedType] {
        let inputs = try schema.typeMap.values.flatMap { type -> [(String, any GraphQLNamedType)] in
            if let object = type as? GraphQLObjectType {
                return try object.fields().flatMap { fieldName, field in
                    field.args.compactMap { argumentName, argument in
                        getNamedType(type: argument.type).map { named in
                            ("\(object.name).\(fieldName)(\(argumentName):)", named)
                        }
                    }
                }
            }
            if let input = type as? GraphQLInputObjectType {
                return try input.fields().compactMap { fieldName, field in
                    getNamedType(type: field.type).map { named in ("\(input.name).\(fieldName)", named) }
                }
            }
            return []
        }
        return Dictionary(uniqueKeysWithValues: inputs)
    }
}
