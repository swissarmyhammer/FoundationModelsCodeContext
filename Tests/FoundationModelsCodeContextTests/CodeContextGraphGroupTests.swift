import Foundation
import FoundationModels
import FoundationModelsExtras
import GraphQL
import Testing

@testable import FoundationModelsCodeContext

/// Tests of the group `code` of the unified GraphQL namespace (Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace", parts 3 to 5), as the
/// tool of `CodeContextTools.make` gives it to a host.
struct CodeContextGraphGroupTests {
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

    /// The root types of the endpoint, with the fields of the group that
    /// delegate to the fields of each one.
    private static let rootTypes: [(name: String, groupFields: @Sendable (GraphQLCatalogGroup) -> Set<String>)] = [
        ("Query", { group in Set(group.standardFields.query.values).union(group.extraFields.query.values) }),
        ("Mutation", { group in Set(group.standardFields.mutation.values).union(group.extraFields.mutation.values) }),
        ("Subscription", { group in Set(group.feeds.values) }),
    ]

    /// The session ids that the endpoint of the group is asked for: no
    /// session, and one session.
    private static let sessions: [String?] = [nil, "session-1"]

    /// A document that each endpoint of the group runs.
    private static let cursorDocument = "{ cursor }"

    /// The texts that Extras generates for the graph group `code`, whose
    /// counted filters name each request.
    private static let generatedDescriptions = GraphQLCatalogGroup.Descriptions(
        queryType: "The queries of the group code. The total of search is a number for: each request.",
        mutationType: "The mutations of the group code. Each one says what it does.",
        field: "The group code.")

    // MARK: - The tools

    /// The `code` tool gives the group, so that a host composes the group
    /// one time.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theCodeToolGivesTheGroup() async throws {
        try await Self.withTools { tools in
            let providers = tools.filter { tool in tool is any GraphQLCatalogGroupProviding }

            #expect(providers.map(\.name) == [CodeTool.name])
        }
    }

    // MARK: - The group

    /// The group has the scope of the session folder, so the host maps a
    /// session to the endpoint of its folder with `with(endpoint:)`.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupHasTheSessionFolderScope() async throws {
        try await Self.withGroup { group, _ in
            #expect(group.scope == .sessionFolder)
        }
    }

    /// The group has the static SDL of the endpoint.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupHasTheSDLOfTheEndpoint() async throws {
        try await Self.withGroup { group, graph in
            #expect(group.sdl == graph.schema)
        }
    }

    /// The group has the marks of the endpoint.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupHasTheMarksOfTheEndpoint() async throws {
        try await Self.withGroup { group, graph in
            #expect(group.fieldMarks == graph.fieldMarks)
        }
    }

    /// The group has the name hints of the endpoint on its own query type, so
    /// the correction of a wrong argument of a composed document names the
    /// real argument.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: CodeContextGraphTests.hintedArguments.indices)
    func theGroupHintsEachWrongArgument(index: Int) async throws {
        let argument = CodeContextGraphTests.hintedArguments[index]
        try await Self.withGroup { group, _ in
            let key = "\(group.queryTypeName).\(argument.field).\(argument.wrong)"

            #expect(group.composedNameHints[key] == argument.real)
        }
    }

    /// Each root field of each root type of the endpoint is a field or a
    /// feed of the group, and the group names no other root field.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: rootTypes.map(\.name))
    func eachFieldOfTheGroupDelegatesToARootField(rootType: String) async throws {
        let groupFields = try #require(Self.rootTypes.first { root in root.name == rootType }?.groupFields)
        try await Self.withGroup { group, graph in
            let schema = try buildSchema(source: graph.schema)
            let type = try #require(schema.getType(name: rootType) as? GraphQLObjectType)

            #expect(groupFields(group) == Set(try type.fields().keys))
        }
    }

    /// The endpoint of the group runs a document, with a session and with no
    /// session.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: sessions)
    func theEndpointOfTheGroupRunsADocument(session: String?) async throws {
        try await Self.withGroup { group, _ in
            let response = try await group.endpoint(session).execute(
                query: Self.cursorDocument, variables: [:], operationName: nil, viewer: nil)
            let data = try #require(try CodeContextGraphTests.object(response)["data"] as? [String: Any])

            #expect(data[GraphQLCatalogGroup.Standard.cursor] is String)
        }
    }

    /// The group states no texts of its own: `CodeQuery`, `CodeMutation` and
    /// its root field have the texts that Extras generates for a graph group,
    /// which claim no change of items.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupHasTheGeneratedDescriptions() async throws {
        try await Self.withGroup { group, _ in
            #expect(group.descriptions == Self.generatedDescriptions)
        }
    }

    /// The total of the standard search is a number for each request, so the
    /// group states the empty counted filter.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theGroupCountsEachRequest() async throws {
        try await Self.withGroup { group, _ in
            #expect(group.countedFilters == [""])
        }
    }

    // MARK: - Helpers

    /// Indexes the fixture, makes the tools of `CodeContextTools.make`, and
    /// gives them to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withTools(_ body: ([any Tool]) async throws -> Void) async throws {
        try await ToolTest.withStartedContext(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension
        ) { context in
            try await body(try CodeContextTools.make(context: context, graph: try CodeContextGraph(context: context)))
        }
    }

    /// Indexes the fixture, and gives the one group of the tools and an
    /// endpoint over the same context to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws, or a failure of
    ///   `#require` when the tools do not give one group.
    private static func withGroup(_ body: (GraphQLCatalogGroup, CodeContextGraph) async throws -> Void)
        async throws
    {
        try await ToolTest.withStartedContext(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension
        ) { context in
            let graph = try CodeContextGraph(context: context)
            let group = try #require(try ToolGroups.collected(from: context, graph: graph).first)
            try await body(group, graph)
        }
    }
}
