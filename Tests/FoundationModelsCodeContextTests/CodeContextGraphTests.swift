import Foundation
import FoundationModelsExtras
import GraphQL
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the `codeContext` GraphQL endpoint: the read-only code
/// intelligence of the files of one session folder, under the endpoint
/// conventions of EXTRAS-9 (D115).
///
/// Each test indexes a small Swift fixture with no project marker, thus no
/// LSP daemon starts and the index layers answer each query. Each line and
/// each column of the endpoint starts at 1.
struct CodeContextGraphTests {
    // MARK: - Constants

    /// The file of the fixture, relative to the workspace root.
    static let fixtureFile = "Greeter.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// The message of the commit of a committed fixture.
    private static let fixtureCommitMessage = "fixture"

    /// A fixture with three symbols: `Greeter.greet()` calls the free
    /// function `helper()`.
    static let fixtureSource = """
        struct Greeter {
            func greet() -> String {
                return helper()
            }
        }

        func helper() -> String {
            "hello"
        }
        """

    /// The line of the declaration of the free function `helper`.
    static let helperLine = 7

    /// The last line of the free function `helper`.
    private static let helperEndLine = 9

    /// A column inside the name `helper` on ``helperLine``.
    private static let helperColumn = 6

    /// The line of the call `helper()` in `greet()`.
    static let callLine = 3

    /// A column inside the name `helper` of the call on ``callLine``.
    static let callColumn = 20

    /// The code of the error of a wrong name: the document fails validation.
    private static let validationFailedCode = "GRAPHQL_VALIDATION_FAILED"

    /// Each wrong name of an argument that a name hint of the endpoint
    /// corrects: the root field, the wrong argument, and the real argument.
    /// No word of the wrong name is in the real name, thus only a hint gives
    /// the real name. One entry stands for each key of
    /// `CodeContextGraph.nameHints`; ``eachNameHintHasAHintedArgument()``
    /// holds the two lists together.
    static let hintedArguments: [(field: String, wrong: String, real: String)] = [
        ("hover", "file", "path"),
        ("definition", "file", "path"),
        ("symbols", "file", "path"),
        ("hover", "character", "column"),
        ("definition", "character", "column"),
        ("position", "file", "path"),
        ("position", "character", "column"),
        ("file", "file", "path"),
        ("findDuplicates", "file", "path"),
        ("blastRadius", "file", "paths"),
    ]

    /// The noun of the standard search of the group `code`: the symbols that
    /// `search` (the root field `searchSymbols`) finds, and that the
    /// operation `search symbols` of the tool finds.
    private static let searchNoun = NounAliasTable(singular: "symbol", plural: "symbols")

    /// The columns of ``searchNoun``: it has its search, and no other column
    /// of a catalog noun.
    private static let searchColumns: Set<GraphQLCatalogColumn> = [.search]

    /// The golden file of the schema.
    private static let goldenFile = PackagePaths.testGoldens.appending(path: "codeContext.graphql")

    // MARK: - Conventions

    /// The endpoint obeys each rule of EXTRAS-9 with no exception, also rule
    /// 9: the `changes` subscription and the root `cursor`.
    @Test
    func theEndpointConforms() async throws {
        try await Self.withGraph { graph, _ in
            let problems = await GraphQLEndpointConformance.problems(
                of: graph, scope: .sessionFolder, codes: CodeContextGraphError.codes, exceptions: [])

            #expect(problems.isEmpty)
        }
    }

    // MARK: - The group and the `code` noun tool

    /// The group check of Extras (`docs/SHARED-SURFACES.md`, "The unified
    /// namespace", part 5) finds no problem in the group `code` and its
    /// model tool, the noun tool `code` (`CodeTool`). It runs beside the old
    /// check ``theEndpointConforms()`` until step 4 of the move.
    @Test
    func theGroupAndItsToolConform() async throws {
        try await Self.withGroupAndCodeTool { group, tool in
            let problems = await GraphQLCatalogGroupConformance.problems(
                group: group, tool: tool, noun: Self.searchNoun, columns: Self.searchColumns)

            #expect(problems == [])
        }
    }

    /// The group check gives no diagnostic for the noun tool `code`: the
    /// group states its owner, and each operation of the tool states its
    /// exposure.
    @Test
    func theGroupCheckGivesNoDiagnosticForTheCodeTool() async throws {
        try await Self.withGroupAndCodeTool { group, tool in
            let diagnostics = GraphQLCatalogGroupConformance.diagnostics(
                group: group, tool: tool, noun: Self.searchNoun)

            #expect(diagnostics == [])
        }
    }

    /// The `op` choices of the fused schema of the noun tool `code` are its
    /// model view: the model form of each operation that the model calls.
    @Test
    func theOpChoicesOfTheCodeToolAreItsModelView() async throws {
        try await Self.withGroupAndCodeTool { _, tool in
            let schema = try TestJSON.encodedObject(tool.parameters)
            let choices = try #require(schema.value(forKeyPath: "properties.op.enum") as? [String])

            #expect(choices == Self.modelViewOps(of: tool))
        }
    }

    /// The description of the noun tool `code` names each operation of its
    /// model view, in the model form that the `op` choices give.
    @Test
    func theDescriptionOfTheCodeToolNamesEachOperationOfItsModelView() async throws {
        try await Self.withGroupAndCodeTool { _, tool in
            let unnamed = Self.modelViewOps(of: tool).filter { op in !tool.description.contains("`\(op)`") }

            #expect(unnamed == [])
        }
    }

    /// The description of the noun tool `code` has each line of the
    /// generated guidance of the group (`toolGuidance(operations:)`), which
    /// names each standard operation of the group that is GraphQL only for
    /// the tool. The guidance check of `problems(group:tool:...)` of Extras
    /// does not run this yet (Extras ^0dsdy3k), so the test runs it.
    @Test
    func theDescriptionOfTheCodeToolHasEachLineOfTheGroupGuidance() async throws {
        try await Self.withGroupAndCodeTool { group, tool in
            let missing = group.toolGuidance(operations: tool.operationDescriptors).filter { line in
                !tool.description.contains(line)
            }

            #expect(missing == [])
        }
    }

    @Test
    func theEndpointHasItsNameVersionAndScope() async throws {
        try await Self.withGraph { graph, _ in
            #expect(graph.endpointDescription.name == "codeContext")
            #expect(graph.endpointDescription.version == "1")
            #expect(graph.endpointDescription.scope == .sessionFolder)
        }
    }

    @Test
    func eachPartOfTheSchemaHasADescription() async throws {
        try await Self.withGraph { graph, _ in
            let schema = try buildSchema(source: graph.schema)
            let undescribed = try GraphQLSchemaDescriptions.undescribed(in: schema)

            #expect(undescribed.isEmpty)
        }
    }

    @Test
    func theSchemaMatchesTheGoldenFile() async throws {
        try await Self.withGraph { graph, _ in
            #expect(GraphQLSchemaGolden.problems(of: graph.schema, against: Self.goldenFile).isEmpty)
        }
    }

    // MARK: - Symbols

    @Test
    func symbolsGivesTheSymbolsOfTheFileWithTheirKindAndLines() async throws {
        try await Self.withGraph { graph, _ in
            let data = try await Self.data(
                of: "{ symbols(path: \"\(Self.fixtureFile)\") { name kind startLine endLine } }", on: graph)

            let symbols = try #require(data["symbols"] as? [[String: Any]])
            let helper = try #require(symbols.first { $0["name"] as? String == "helper" })
            #expect(helper["kind"] as? String == "FUNCTION")
            #expect(helper["startLine"] as? Int == Self.helperLine)
            #expect(helper["endLine"] as? Int == Self.helperEndLine)
        }
    }

    @Test
    func symbolsGivesTheSymbolsInSourceOrder() async throws {
        try await Self.withGraph { graph, _ in
            let data = try await Self.data(of: "{ symbols(path: \"\(Self.fixtureFile)\") { name } }", on: graph)

            let names = try #require(data["symbols"] as? [[String: Any]]).compactMap { $0["name"] as? String }
            #expect(names == ["Greeter", "greet", "helper"])
        }
    }

    @Test
    func anAbsolutePathInTheFolderGivesTheSymbolsOfTheFile() async throws {
        try await Self.withGraph { graph, context in
            let path = context.rootDirectory.appending(path: Self.fixtureFile).path

            let data = try await Self.data(of: "{ symbols(path: \"\(path)\") { name } }", on: graph)

            #expect(try #require(data["symbols"] as? [[String: Any]]).count == 3)
        }
    }

    // MARK: - Hover

    @Test
    func hoverGivesTheTextOfTheSymbolAtThePosition() async throws {
        try await Self.withGraph { graph, _ in
            let data = try await Self.data(
                of: "{ hover(path: \"\(Self.fixtureFile)\", line: \(Self.helperLine), column: \(Self.helperColumn)) { text } }",
                on: graph)

            let hover = try #require(data["hover"] as? [String: Any])
            #expect((hover["text"] as? String)?.contains("helper") == true)
        }
    }

    @Test
    func hoverGivesNullWhenNoLayerHasData() async throws {
        try await Self.withGraph { graph, _ in
            let data = try await Self.data(
                of: "{ hover(path: \"Missing.swift\", line: 1, column: 1) { text } }", on: graph)

            #expect(data["hover"] is NSNull)
        }
    }

    // MARK: - Definition

    @Test
    func definitionGivesThePathAndLineOfTheDefinitionOfTheCall() async throws {
        try await Self.withGraph { graph, _ in
            let data = try await Self.data(
                of: "{ definition(path: \"\(Self.fixtureFile)\", line: \(Self.callLine), column: \(Self.callColumn)) { path line } }",
                on: graph)

            let locations = try #require(data["definition"] as? [[String: Any]])
            #expect(locations.map { "\($0["path"] ?? "") \($0["line"] ?? "")" } == ["\(Self.fixtureFile) \(Self.helperLine)"])
        }
    }

    // MARK: - Refusals

    @Test
    func aPathOutsideTheFolderGivesInvalidPath() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run("{ symbols(path: \"../\(Self.fixtureFile)\") { name } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_PATH"])
        }
    }

    @Test
    func anAbsolutePathOutsideTheFolderGivesInvalidPath() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run("{ symbols(path: \"/etc/hosts\") { name } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_PATH"])
        }
    }

    @Test
    func aLineOfZeroGivesInvalidPosition() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run(
                "{ hover(path: \"\(Self.fixtureFile)\", line: 0, column: 1) { text } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_POSITION"])
        }
    }

    @Test
    func aColumnOfZeroGivesInvalidPosition() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run(
                "{ definition(path: \"\(Self.fixtureFile)\", line: 1, column: 0) { path } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_POSITION"])
        }
    }

    // MARK: - Wrong names

    /// A wrong name of a root field is not rewritten: the document fails
    /// validation.
    @Test
    func aWrongRootFieldFailsValidation() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run("{ listSymbols(path: \"\(Self.fixtureFile)\") { name } }", on: graph)

            #expect(try Self.codes(of: response) == [Self.validationFailedCode])
        }
    }

    /// The correction of a wrong name of a root field names the near real
    /// field.
    @Test
    func theCorrectionOfAWrongRootFieldNamesTheRealField() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run("{ getHover(path: \"\(Self.fixtureFile)\", line: 1, column: 1) { text } }", on: graph)

            #expect(try Self.corrections(of: response).first?.contains("\"hover\"") == true)
        }
    }

    /// Each name hint of the endpoint has one entry in ``hintedArguments``
    /// with its real name, thus the tests of each hint reach every key, and a
    /// new or misspelled key fails.
    @Test
    func eachNameHintHasAHintedArgument() {
        let tested = Dictionary(
            uniqueKeysWithValues: Self.hintedArguments.map { argument in
                ("Query.\(argument.field).\(argument.wrong)", argument.real)
            })

        #expect(tested == CodeContextGraph.nameHints)
    }

    /// The endpoint states, as its `GraphQLEndpoint.nameHints`, the hints that
    /// its doors pass to the engine and to the gate
    /// (`CodeContextGraph.nameHints`), thus a door in front of the endpoint
    /// gives the same correction as the endpoint.
    @Test
    func theEndpointStatesTheHintsOfItsDoors() async throws {
        try await Self.withGraph { graph, _ in
            #expect(graph.nameHints == CodeContextGraph.nameHints)
        }
    }

    /// The correction of a wrong argument that shares no word with its real
    /// name names the real name of the name hint of the endpoint.
    @Test(arguments: hintedArguments.indices)
    func theCorrectionOfAWrongArgumentNamesTheHintedName(index: Int) async throws {
        let argument = Self.hintedArguments[index]
        try await Self.withGraph { graph, _ in
            let response = try await Self.run(
                "{ \(argument.field)(\(argument.wrong): \"\(Self.fixtureFile)\", line: 1, column: 1) { __typename } }",
                on: graph)

            #expect(try Self.corrections(of: response).first?.contains("Did you mean \"\(argument.real)\"") == true)
        }
    }

    /// A wrong name of the subscription field fails validation, with the
    /// correction that names `changes`.
    @Test
    func theCorrectionOfAWrongSubscriptionFieldNamesChanges() async throws {
        try await Self.withGraph { graph, _ in
            let stream = try await graph.subscribe(
                query: "subscription { codeContextChanges { cursor } }", variables: [:], operationName: nil,
                viewer: nil)
            var iterator = stream.makeAsyncIterator()
            let response = try #require(try await iterator.next())

            #expect(try Self.corrections(of: response).first?.contains("\"changes\"") == true)
        }
    }

    // MARK: - Changes

    @Test
    func aRebuildOfTheIndexGivesOneChangeWithTheFileInChanged() async throws {
        try await Self.withGraph { graph, context in
            let start = try #require(try await Self.data(of: "{ cursor }", on: graph)["cursor"] as? String)
            try await context.rebuildIndex(layer: .treeSitter)
            // A live stream does not end, thus the read waits only for a change that the log keeps.
            #expect(try await Self.data(of: "{ cursor }", on: graph)["cursor"] as? String != start)

            let stream = try await graph.subscribe(
                query: "subscription($after: String) { changes(after: $after) { added changed removed } }",
                variables: ["after": .string(start)], operationName: nil, viewer: nil)
            var iterator = stream.makeAsyncIterator()
            let response = try #require(try await iterator.next())

            let change = try #require(try Self.object(response)["data"] as? [String: Any])["changes"] as? [String: Any]
            #expect(change?["changed"] as? [String] == [Self.fixtureFile])
        }
    }

    // MARK: - Helpers

    /// Indexes the fixture, and gives the group `code` of the endpoint and
    /// the noun tool `code` over the same context to `body`, as a host
    /// mounts the tool.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    private static func withGroupAndCodeTool(
        _ body: (GraphQLCatalogGroup, any OperationDescribing) async throws -> Void
    ) async throws {
        try await withGraph { graph, context in
            try await body(graph.catalogGroup, try CodeTool.make(context: context))
        }
    }

    /// Gives the model form of each operation of the model view of a tool,
    /// in the order of the tool.
    ///
    /// - Parameter tool: The tool.
    /// - Returns: The `op` of each model form.
    private static func modelViewOps(of tool: any OperationDescribing) -> [String] {
        ModelOperationName.of(descriptors: tool.modelOperationDescriptors, inTool: tool.name).map(\.op)
    }

    /// Indexes the fixture, makes the endpoint over the started context, and
    /// gives both to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    static func withGraph(
        _ body: (CodeContextGraph, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withGraph(source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension, body)
    }

    /// Indexes a fixture, makes the endpoint over the started context, and
    /// gives both to `body`.
    ///
    /// - Parameters:
    ///   - source: The source text of the fixture.
    ///   - file: The path of the fixture file, relative to the session
    ///     folder.
    ///   - embeddingDimension: The dimension of the fake embedder.
    ///   - body: The test body.
    /// - Throws: The error of the setup or of `body`.
    static func withGraph(
        source: String, file: String, embeddingDimension: Int,
        _ body: (CodeContextGraph, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withGraph(
            files: [GraphFixtureFile(path: file, source: source)], embeddingDimension: embeddingDimension
        ) { graph, context, _ in
            try await body(graph, context)
        }
    }

    /// Writes the files of a fixture to a new workspace, commits them in a
    /// new git repository when `committed` is true, indexes them, makes the
    /// endpoint over the started context, and gives the endpoint, the context
    /// and the workspace to `body`.
    ///
    /// This is the one setup of each graph test; a test keeps only its
    /// fixture data.
    ///
    /// - Parameters:
    ///   - files: The files of the fixture, written in this order.
    ///   - committed: Whether the files are committed in a new git
    ///     repository before the index pass.
    ///   - embeddingDimension: The dimension of the fake embedder.
    ///   - body: The test body.
    /// - Throws: The error of the setup or of `body`.
    static func withGraph(
        files: [GraphFixtureFile], committed: Bool = false,
        embeddingDimension: Int = CodeContextGraphTests.embeddingDimension,
        _ body: (CodeContextGraph, CodeContext<FakeLanguageServerConnection>, GraphWorkspace) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            for file in files {
                try write(file.source, to: file.path, in: root)
            }
            let commit = committed ? try commitFixture(in: root) : nil
            let workspace = GraphWorkspace(root: root, commit: commit)
            try await ToolTest.withStartedContext(rootDirectory: root, embeddingDimension: embeddingDimension) {
                context in
                try await body(try CodeContextGraph(context: context), context, workspace)
            }
        }
    }

    /// Writes one Rust file and a Cargo manifest to a new workspace, starts a
    /// context whose Rust server runs on the fake connection, waits for the
    /// first index pass, and gives the endpoint and the liveness of the fake
    /// server process to `body`.
    ///
    /// This is the one setup of each graph test that needs a live language
    /// server (``FakeRustServer``).
    ///
    /// - Parameters:
    ///   - source: The source text of the Rust file.
    ///   - file: The path of the Rust file, relative to the session folder.
    ///   - configureConnection: Scripts each fake connection that the
    ///     context makes, with the workspace root.
    ///   - body: The test body.
    /// - Throws: The error of the setup or of `body`.
    static func withRustGraph(
        source: String, file: String,
        configureConnection: @escaping @Sendable (FakeLanguageServerConnection, URL) async -> Void = { _, _ in },
        _ body: (CodeContextGraph, ProcessState) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            try await withTemporaryWorkspace { binaryDirectory in
                try write(source, to: file, in: root)
                try FakeRustServer.writeWorkspace(root: root, binaryDirectory: binaryDirectory)
                let processState = ProcessState()
                let context = try await CodeContext<FakeLanguageServerConnection>(
                    rootDirectory: root,
                    embedder: nil,
                    selection: selectingEveryCandidateFactory(),
                    eventSource: FakeFileEventSource(),
                    autoInstall: LspAutoInstall(isEnabled: false),
                    serverSpecs: FakeRustServer.serverSpecs(searching: binaryDirectory),
                    connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: processState) {
                        connection in
                        await configureConnection(connection, root)
                    }
                )
                try await context.start()
                await context.waitForFirstIndexPass()
                try await withAsyncCleanup {
                    try await body(try CodeContextGraph(context: context), processState)
                } cleanup: {
                    await context.stop()
                }
            }
        }
    }

    /// Makes a git repository in a workspace and commits each file of it.
    ///
    /// - Parameter root: The workspace root.
    /// - Returns: The commit.
    /// - Throws: An error of git.
    private static func commitFixture(in root: URL) throws -> String {
        try GitFixture.initRepo(at: root)
        return try GitFixture.commitAll(in: root, message: fixtureCommitMessage)
    }

    /// The viewer of a person: the caller of a test of a mutation. A mutation
    /// of a call with no viewer, no `ToolContext` and no child run gives
    /// `UNKNOWN_CALLER`.
    static let person = GraphQLViewer(clientId: "graph-test-device")

    /// Runs one document.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - graph: The endpoint.
    ///   - viewer: The viewer of the call. The default is `nil`: a query
    ///     needs no known caller.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint.
    static func run(_ query: String, on graph: CodeContextGraph, as viewer: GraphQLViewer? = nil) async throws -> String {
        try await graph.execute(query: query, variables: [:], operationName: nil, viewer: viewer)
    }

    /// Runs one document in the `ToolContext` of a model run, with no viewer:
    /// the gate of the endpoint reads the origin of the call from `context`.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - graph: The endpoint.
    ///   - context: The context of the run that sends the document.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint.
    static func run(_ query: String, on graph: CodeContextGraph, in context: ToolContext) async throws -> String {
        try await ToolContext.$current.withValue(context) {
            try await run(query, on: graph)
        }
    }

    /// Runs one document as a root model run sends it: in the context of
    /// ``RunContexts/modelRun()``, with no viewer.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - graph: The endpoint.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint.
    static func runAsModelRun(_ query: String, on graph: CodeContextGraph) async throws -> String {
        try await run(query, on: graph, in: RunContexts.modelRun())
    }

    /// Runs one document and reads the `data` object of its response.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - graph: The endpoint.
    ///   - viewer: The viewer of the call. The default is `nil`: a query
    ///     needs no known caller.
    /// - Returns: The `data` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require` when the
    ///   response has no `data` object.
    static func data(
        of query: String, on graph: CodeContextGraph, as viewer: GraphQLViewer? = nil
    ) async throws -> [String: Any] {
        try #require(try object(await run(query, on: graph, as: viewer))["data"] as? [String: Any])
    }

    /// Reads the JSON text of one response as a JSON object.
    ///
    /// - Parameter response: The JSON text.
    /// - Returns: The object.
    /// - Throws: A failure of `#require` when the text is not an object.
    static func object(_ response: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any])
    }

    /// Gives the `extensions.code` of each error of one response.
    ///
    /// - Parameter response: The JSON text.
    /// - Returns: The codes, in order.
    /// - Throws: A failure of `#require` when the text is not an object.
    static func codes(of response: String) throws -> [String] {
        try extensions(of: response, key: "code")
    }

    /// Gives the `extensions.correction` of each error of one response: the
    /// correction of a wrong name.
    ///
    /// - Parameter response: The JSON text.
    /// - Returns: The corrections, in order.
    /// - Throws: A failure of `#require` when the text is not an object.
    static func corrections(of response: String) throws -> [String] {
        try extensions(of: response, key: "correction")
    }

    /// Gives one text key of the `extensions` of each error of one response.
    ///
    /// - Parameters:
    ///   - response: The JSON text.
    ///   - key: The key in `extensions`, for example `code`.
    /// - Returns: The texts, in order, of each error that has the key.
    /// - Throws: A failure of `#require` when the text is not an object.
    private static func extensions(of response: String, key: String) throws -> [String] {
        let errors = try object(response)["errors"] as? [[String: Any]] ?? []
        return errors.compactMap { error in (error["extensions"] as? [String: Any])?[key] as? String }
    }
}

/// One file of a graph fixture.
struct GraphFixtureFile: Sendable {
    /// The path of the file, relative to the workspace root.
    let path: String

    /// The text of the file.
    let source: String
}

/// The workspace of a graph fixture, as
/// ``CodeContextGraphTests/withGraph(files:committed:embeddingDimension:_:)``
/// made it.
struct GraphWorkspace: Sendable {
    /// The workspace root.
    let root: URL

    /// The commit of the fixture files, or `nil` when the fixture is not
    /// committed.
    let commit: String?
}
