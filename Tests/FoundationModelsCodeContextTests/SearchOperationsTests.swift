import Foundation
import FoundationModels
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the search operations (`Tools/Search/`): the operations of their
/// mark set, fused into one test tool.
///
/// Each test indexes a small Swift fixture and calls the test tool as a host
/// calls it: with a `GeneratedContent` payload. The fixture has no project
/// marker, so no LSP daemon starts, and the tree-sitter layer gives the
/// symbols and the call edges.
struct SearchOperationsTests {
    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Greeter.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// A fixture with two symbols: `Greeter.greet()` calls the free function
    /// `helper()`.
    private static let fixtureSource = """
        struct Greeter {
            func greet() -> String {
                return helper()
            }
        }

        func helper() -> String {
            "hello"
        }
        """

    /// The shared description of the `query` parameter.
    private static let queryDescription =
        "Text to search for: a symbol name for `get symbol` and `search symbols`, or free text for `search code`."

    /// The shared description of the `symbol` parameter.
    private static let symbolDescription =
        "For `get callgraph`: a symbol name, or a `<file>:<line>:<column>` locator with 1-based numbers, whose file is a path relative to the workspace root, or absolute in it. "
        + "For `get blastradius`: the name of a symbol inside the one path of `paths`."

    /// The shared description of the `file` parameter.
    private static let fileDescription = "A file path relative to the workspace root, or absolute in it."

    /// The description of the `astQuery` parameter.
    private static let astQueryDescription =
        "A tree-sitter S-expression query, for example `(function_declaration) @function`."

    /// An S-expression query that matches each Swift function declaration.
    private static let astQuery = "(function_declaration) @function"

    /// The language of the fixture, for the `query ast` calls.
    private static let fixtureLanguage = "swift"

    /// The glob of the `grep code` calls that give a glob, and of the
    /// `get blastradius` calls that give a glob. It matches the fixture file.
    private static let fixtureGlob = "*.swift"

    /// The regular expression of the `grep code` calls. It matches the free
    /// function of the fixture.
    private static let grepPattern = "helper"

    /// The free text of the `search code` calls.
    private static let searchText = "hello"

    /// The maximum number of results of the calls that give a maximum.
    private static let callMaxResults = 5

    /// The number of hits of the `search code` calls that give a number.
    private static let callTopK = 3

    /// The minimum similarity of the `find duplicates` calls that give one.
    private static let callMinSimilarity = 0.5

    /// The minimum chunk size, in bytes, of the `find duplicates` calls that
    /// give one.
    private static let callMinChunkBytes = 1

    /// The maximum number of duplicates for one chunk of the `find duplicates`
    /// calls that give one.
    private static let callMaxPerChunk = 2

    /// Indexes the fixture, makes the tool, and gives the tool and the
    /// `CodeContext` to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withIndexedTool(
        selection: @escaping SelectionFactory = selectingEveryCandidateFactory(),
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await ToolTest.withIndexedTool(
            source: fixtureSource,
            file: fixtureFile,
            embeddingDimension: embeddingDimension,
            selection: selection,
            make: ToolTest.fusing(operationSet: ToolTest.searchOperationSet),
            body
        )
    }

    // MARK: - The operations

    @Test
    func eachOperationReturnsTheJSONOfTheEngineResult() async throws {
        try await Self.withIndexedTool { tool, context in
            let symbol = try await context.getSymbol(query: "greet", maxResults: 1)
            let matches = try await context.searchSymbol(query: "helper", kind: .function, maxResults: 1)
            let locations = try await context.listSymbols(file: Self.fixtureFile)
            let graph = try await context.callGraph(of: "helper", direction: .inbound, maxDepth: 1)
            let radius = try await context.blastRadius(file: Self.fixtureFile, symbol: "helper", maxHops: 1)

            #expect(symbol.symbols.contains { $0.name == "greet" })
            #expect(matches.contains { $0.name == "helper" })
            #expect(locations.symbols.contains { $0.name == "helper" })
            #expect(graph.root.name == "helper")
            #expect(!radius.roots.isEmpty)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: ["op": "get symbol", "query": "greet", "maxResults": 1]),
                        try TestJSON.encodedText(symbol)
                    ),
                    (
                        GeneratedContent(properties: ["op": "list symbol", "file": Self.fixtureFile]),
                        try TestJSON.encodedText(locations)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get callgraph", "symbol": "helper", "direction": "INBOUND", "maxDepth": 1,
                        ]),
                        try TestJSON.encodedText(graph)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get blastradius", "file": [Self.fixtureFile], "symbol": "helper", "maxHops": 1,
                        ]),
                        try TestJSON.encodedText(radius)
                    ),
                ],
                on: tool
            )
            try await ToolTest.expectEachPage(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "search symbols", "query": "helper", "kind": "Function", "maxResults": 1,
                        ]),
                        try TestJSON.toolArray(matches)
                    )
                ],
                on: tool
            )
        }
    }

    @Test
    func defaultsMatchTheDirectEngineCall() async throws {
        try await Self.withIndexedTool { tool, context in
            let graph = try await context.callGraph(of: "greet")
            let radius = try await context.blastRadius(file: Self.fixtureFile)
            let symbol = try await context.getSymbol(query: "greet")
            // `Greeter` and `Greeter.greet` have the same score, so this query
            // shows that the engine gives the tied matches a fixed order.
            let matches = try await context.searchSymbol(query: "greet")

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: ["op": "get callgraph", "symbol": "greet"]),
                        try TestJSON.encodedText(graph)
                    ),
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "file": [Self.fixtureFile]]),
                        try TestJSON.encodedText(radius)
                    ),
                    (
                        GeneratedContent(properties: ["op": "get symbol", "query": "greet"]),
                        try TestJSON.encodedText(symbol)
                    ),
                ],
                on: tool
            )
            try await ToolTest.expectEachPage(
                [(GeneratedContent(properties: ["op": "search symbols", "query": "greet"]), try TestJSON.toolArray(matches))],
                on: tool
            )
        }
    }

    // MARK: - The blast radius of a scope

    /// The callee file of the scope fixture. Its name sorts before
    /// `scopeCallerFile`, thus the index pass reads the callee first, and the
    /// tree-sitter layer can resolve the call of the caller to it.
    private static let scopeCalleeFile = "Callee.swift"

    /// The caller file of the scope fixture.
    private static let scopeCallerFile = "Caller.swift"

    /// The committed text of the callee file.
    private static let scopeCalleeSource = """
        func helper() -> String {
            "hello"
        }
        """

    /// The text of the callee file after the change that the scope finds.
    private static let scopeChangedCalleeSource = """
        func helper() -> String {
            "hello, world"
        }
        """

    /// The text of the caller file: `greet()` calls `helper()`.
    private static let scopeCallerSource = """
        func greet() -> String {
            helper()
        }
        """

    /// The commit of the scope `sha` calls: the commit before `HEAD`. The
    /// resolver reads a single commit name as `<name>..HEAD`, thus this name
    /// selects the files of the last commit.
    private static let lastCommitSha = "HEAD~1"

    /// Makes a git repository with the scope fixture, changes the callee file
    /// after the first commit, and gives the tool and the `CodeContext` to
    /// `body`.
    ///
    /// - Parameters:
    ///   - commitsTheChange: When `true`, a second commit holds the change of
    ///     the callee file, and the working tree is clean. When `false`, the
    ///     change stays in the working tree.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withChangedScopeFixture(
        commitsTheChange: Bool,
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            try write(scopeCalleeSource, to: scopeCalleeFile, in: root)
            try write(scopeCallerSource, to: scopeCallerFile, in: root)
            try GitFixture.initRepo(at: root)
            try GitFixture.commitAll(in: root, message: "initial")
            try write(scopeChangedCalleeSource, to: scopeCalleeFile, in: root)
            if commitsTheChange {
                try GitFixture.commitAll(in: root, message: "change the callee")
            }

            try await ToolTest.withStartedContext(rootDirectory: root, embeddingDimension: embeddingDimension) { context in
                try await body(try ToolTest.fusing(operationSet: ToolTest.searchOperationSet)(CodeContextToolContext(operating: context)), context)
            }
        }
    }

    /// Expects that `radius` gives `greet()` of the caller file as the one
    /// affected symbol.
    ///
    /// - Parameter radius: The blast radius of a scope that holds the callee
    ///   file.
    private static func expectTheCallerIsTheOneAffectedSymbol(of radius: BlastRadius) {
        #expect(!radius.roots.isEmpty, "the changed callee file has indexed symbols")
        let affected = radius.hops.flatMap(\.symbols)
        #expect(affected.map(\.name) == ["greet"])
        #expect(affected.map(\.filePath) == [scopeCallerFile])
    }

    @Test
    func blastRadiusOfTheWorkingTreeGivesTheCallersOfAChangedFile() async throws {
        try await Self.withChangedScopeFixture(commitsTheChange: false) { _, context in
            Self.expectTheCallerIsTheOneAffectedSymbol(of: try await context.blastRadius(scope: .workingTree))
        }
    }

    @Test
    func theScopeWorkingGivesTheBlastRadiusOfTheWorkingTree() async throws {
        try await Self.withChangedScopeFixture(commitsTheChange: false) { tool, context in
            let radius = try await context.blastRadius(scope: .workingTree)
            Self.expectTheCallerIsTheOneAffectedSymbol(of: radius)

            try await ToolTest.expectEachCall(
                [
                    (GeneratedContent(properties: ["op": "get blastradius", "scope": "working"]), try TestJSON.encodedText(radius)),
                    (GeneratedContent(properties: ["op": "get blastradius", "mode": "working"]), try TestJSON.encodedText(radius)),
                ],
                on: tool
            )
        }
    }

    @Test
    func aCommitAsTheScopeGivesTheBlastRadiusOfTheLastCommit() async throws {
        try await Self.withChangedScopeFixture(commitsTheChange: true) { tool, context in
            let radius = try await context.blastRadius(scope: .sha(Self.lastCommitSha))
            Self.expectTheCallerIsTheOneAffectedSymbol(of: radius)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "scope": Self.lastCommitSha]),
                        try TestJSON.encodedText(radius)
                    ),
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "sha": Self.lastCommitSha]),
                        try TestJSON.encodedText(radius)
                    ),
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "commit": Self.lastCommitSha]),
                        try TestJSON.encodedText(radius)
                    ),
                ],
                on: tool
            )
        }
    }

    @Test
    func aGlobFileGivesTheBlastRadiusOfEachMatchingFile() async throws {
        try await Self.withIndexedTool { tool, context in
            let radius = try await context.blastRadius(paths: [Self.fixtureGlob], maxHops: CodeContextDefaults.blastRadiusMaxHops)
            #expect(!radius.roots.isEmpty, "the glob matches the fixture file")

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "file": [Self.fixtureGlob]]),
                        try TestJSON.encodedText(radius)
                    ),
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.fixtureGlob]]),
                        try TestJSON.encodedText(radius)
                    ),
                ],
                on: tool
            )
        }
    }

    @Test
    func aPathGivesTheBlastRadiusOfTheFile() async throws {
        try await Self.withIndexedTool { tool, context in
            let radius = try await context.blastRadius(file: Self.fixtureFile, symbol: "helper")

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get blastradius", "paths": [Self.fixtureFile], "symbol": "helper",
                        ]),
                        try TestJSON.encodedText(radius)
                    )
                ],
                on: tool
            )
        }
    }

    // MARK: - The aliases

    @Test
    func aliasesDispatchToTheCanonicalOperation() async throws {
        try await Self.withIndexedTool { tool, context in
            let graph = try TestJSON.encodedText(try await context.callGraph(of: "greet"))
            let symbol = try TestJSON.encodedText(try await context.getSymbol(query: "greet"))
            let locations = try TestJSON.encodedText(try await context.listSymbols(file: Self.fixtureFile))
            let matches = try TestJSON.toolArray(try await context.searchSymbol(query: "greet"))

            try await ToolTest.expectEachCall(
                [
                    (GeneratedContent(properties: ["op": "get call_graph", "symbol": "greet"]), graph),
                    (GeneratedContent(properties: ["op": "callgraph get", "symbol": "greet"]), graph),
                    (GeneratedContent(properties: ["op": "get symbol", "name": "greet"]), symbol),
                    (GeneratedContent(properties: ["op": "list symbol", "path": Self.fixtureFile]), locations),
                ],
                on: tool
            )
            try await ToolTest.expectEachPage(
                [(GeneratedContent(properties: ["op": "search symbol", "query": "greet"]), matches)],
                on: tool
            )
        }
    }

    // MARK: - The parameters of the endpoint

    @Test
    func aFilterKeepsTheMatchesThatPassItLikeTheKind() async throws {
        try await Self.withIndexedTool { tool, context in
            let methods = try TestJSON.toolArray(try await context.searchSymbol(query: "greet", kind: .method))

            try await ToolTest.expectEachPage(
                [
                    (GeneratedContent(properties: ["op": "search symbols", "query": "greet", "filter": "kind:method"]), methods),
                    (GeneratedContent(properties: ["op": "search symbols", "query": "greet", "kind": "method"]), methods),
                ],
                on: tool
            )
        }
    }

    @Test
    func aFilterThatDoesNotParseGivesInvalidQuery() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(
                GeneratedContent(properties: ["op": "search symbols", "query": "greet", "filter": "kind:method )"])
            )

            let answer = try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any]
            #expect(answer?["code"] as? String == "INVALID_QUERY")
        }
    }

    @Test
    func aFileKeepsOnlyTheAstMatchesOfThatFile() async throws {
        try await Self.withIndexedTool { tool, context in
            let ast = try await context.queryAST(language: Self.fixtureLanguage, query: Self.astQuery)
            let other = QueryASTResult(matches: [], filesScanned: ast.filesScanned, truncated: false)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                            "path": Self.fixtureFile,
                        ]),
                        try TestJSON.encodedText(ast)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                            "file": "Other.swift",
                        ]),
                        try TestJSON.encodedText(other)
                    ),
                ],
                on: tool
            )
        }
    }

    @Test
    func firstIsTheMaximumNumberOfAstMatches() async throws {
        try await Self.withIndexedTool { tool, context in
            let one = try await context.queryAST(
                language: Self.fixtureLanguage, query: Self.astQuery, options: QueryASTOptions(maxResults: 1))

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                            "first": 1,
                        ]),
                        try TestJSON.encodedText(one)
                    )
                ],
                on: tool
            )
        }
    }

    // MARK: - The corrective output

    @Test
    func anUnknownSymbolForGetCallgraphGivesACorrectiveString() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(
                GeneratedContent(properties: ["op": "get callgraph", "symbol": "noSuchSymbol"])
            )

            #expect(
                try ToolTest.decodedString(output)
                    == ToolSupport.correctiveMessage(for: .notFound("symbol not found: noSuchSymbol"))
            )
        }
    }

    @Test
    func anInvalidDirectionGivesACorrectiveString() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get callgraph", "symbol": "greet", "direction": "sideways",
                ])
            )

            #expect(
                try ToolTest.decodedString(output)
                    == "`sideways` is not a valid value for `direction`. Use one of: inbound, outbound, both."
            )
        }
    }

    @Test
    func getBlastradiusWithNoTargetGivesTheMessageOfTheEndpoint() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(GeneratedContent(properties: ["op": "get blastradius"]))

            #expect(try ToolTest.decodedString(output) == CodeContextGraphError.invalidTarget(.noTarget).message)
        }
    }

    @Test
    func getBlastradiusWithAFileAndAScopeGivesTheMessageOfTheEndpoint() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(
                GeneratedContent(properties: ["op": "get blastradius", "file": [Self.fixtureFile], "scope": "working"])
            )

            #expect(try ToolTest.decodedString(output) == CodeContextGraphError.invalidTarget(.pathsAndScope).message)
        }
    }

    @Test
    func getBlastradiusWithASymbolForAScopeOfFilesGivesACorrectiveString() async throws {
        try await Self.withIndexedTool { tool, _ in
            try await ToolTest.expectEachCorrectiveMessage(
                [
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "scope": "working", "symbol": "helper"]),
                        ["Give symbol only with exactly one path"]
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get blastradius", "scope": Self.lastCommitSha, "symbol": "helper",
                        ]),
                        ["Give symbol only with exactly one path"]
                    ),
                    (
                        GeneratedContent(properties: ["op": "get blastradius", "file": [Self.fixtureGlob], "symbol": "helper"]),
                        ["Give symbol only with exactly one path"]
                    ),
                ],
                on: tool
            )
        }
    }

    // MARK: - The parameter descriptions

    /// Each operation that has a shared parameter gives it the shared text,
    /// also an operation that is GraphQL only.
    @Test
    func sharedParameterDescriptionsAreTheSharedText() async throws {
        try await Self.withIndexedTool { tool, _ in
            let descriptions: [(name: String, expected: String)] = [
                (name: "query", expected: Self.queryDescription),
                (name: "symbol", expected: Self.symbolDescription),
                (name: "file", expected: Self.fileDescription),
            ]
            // `query ast` gives `file` its own text, as it does for `astQuery`.
            let ownTexts: [String: Set<String>] = [
                "file": [ParameterGuide.queryAstFile]
            ]

            for parameter in descriptions {
                let texts = Set(
                    tool.operationDescriptors.flatMap(\.parameters).filter { $0.name == parameter.name }.map(\.description))
                #expect(texts == Set([parameter.expected]).union(ownTexts[parameter.name] ?? []), "parameter: \(parameter.name)")
            }
        }
    }

    /// `query ast` takes its S-expression in `astQuery`, with its own text.
    @Test
    func queryAstHasTheAstQueryParameter() async throws {
        try await Self.withIndexedTool { tool, _ in
            let queryAst = try #require(tool.operationDescriptors.first { $0.opString == "query ast" })
            let astQuery = try #require(queryAst.parameters.first { $0.name == "astQuery" })

            #expect(astQuery.description == Self.astQueryDescription)
        }
    }

    // MARK: - The text, similarity and AST operations

    @Test
    func eachNewOperationReturnsTheJSONOfTheEngineResult() async throws {
        try await Self.withIndexedTool { tool, context in
            let grep = try await context.grepCode(
                pattern: Self.grepPattern,
                languages: [Self.fixtureLanguage],
                filePattern: Self.fixtureGlob,
                maxResults: Self.callMaxResults
            )
            let hits = try await context.searchCode(query: Self.searchText, topK: Self.callTopK)
            let duplicates = try await context.findDuplicates(
                file: Self.fixtureFile,
                minSimilarity: Self.callMinSimilarity,
                minChunkBytes: Self.callMinChunkBytes,
                maxPerChunk: Self.callMaxPerChunk
            )
            let ast = try await context.queryAST(
                language: Self.fixtureLanguage,
                query: Self.astQuery,
                options: QueryASTOptions(maxResults: Self.callMaxResults)
            )

            #expect(grep.pattern == Self.grepPattern)
            #expect(hits.query == Self.searchText)
            #expect(!ast.matches.isEmpty)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "grep code", "pattern": Self.grepPattern, "languages": [Self.fixtureLanguage],
                            "filePattern": Self.fixtureGlob, "maxResults": Self.callMaxResults,
                        ]),
                        try TestJSON.encodedText(grep)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "find duplicates", "file": Self.fixtureFile,
                            "minSimilarity": Self.callMinSimilarity, "minChunkBytes": Self.callMinChunkBytes,
                            "maxPerChunk": Self.callMaxPerChunk,
                        ]),
                        try TestJSON.encodedText(duplicates)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                            "maxResults": Self.callMaxResults,
                        ]),
                        try TestJSON.encodedText(ast)
                    ),
                ],
                on: tool
            )
            try await ToolTest.expectEachPage(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "search code", "query": Self.searchText, "topK": Self.callTopK,
                        ]),
                        try TestJSON.toolArray(hits.hits)
                    )
                ],
                on: tool
            )
        }
    }

    @Test
    func newOperationDefaultsMatchTheDirectEngineCall() async throws {
        try await Self.withIndexedTool { tool, context in
            let grep = try await context.grepCode(pattern: Self.grepPattern)
            let hits = try await context.searchCode(query: Self.searchText)
            let duplicates = try await context.findDuplicates()
            let ast = try await context.queryAST(language: Self.fixtureLanguage, query: Self.astQuery)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: ["op": "grep code", "pattern": Self.grepPattern]),
                        try TestJSON.encodedText(grep)
                    ),
                    (
                        GeneratedContent(properties: ["op": "find duplicates"]),
                        try TestJSON.encodedText(duplicates)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                        ]),
                        try TestJSON.encodedText(ast)
                    ),
                ],
                on: tool
            )
            try await ToolTest.expectEachPage(
                [(GeneratedContent(properties: ["op": "search code", "query": Self.searchText]), try TestJSON.toolArray(hits.hits))],
                on: tool
            )
        }
    }

    @Test
    func newOperationAliasesDispatch() async throws {
        try await Self.withIndexedTool { tool, context in
            let grep = try TestJSON.encodedText(try await context.grepCode(pattern: Self.grepPattern))
            let limited = try TestJSON.toolArray(
                try await context.searchCode(query: Self.searchText, topK: Self.callMaxResults).hits
            )
            let ast = try TestJSON.encodedText(
                try await context.queryAST(language: Self.fixtureLanguage, query: Self.astQuery)
            )

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "query ast", "language": Self.fixtureLanguage, "query": Self.astQuery,
                        ]),
                        ast
                    ),
                    (GeneratedContent(properties: ["op": "grep code", "regex": Self.grepPattern]), grep),
                ],
                on: tool
            )
            try await ToolTest.expectEachPage(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "search code", "query": Self.searchText, "k": Self.callMaxResults,
                        ]),
                        limited
                    )
                ],
                on: tool
            )
        }
    }

    @Test
    func aSelectionErrorIsTheErrorOfTheSearchCodeToolCall() async throws {
        let model = FakeLanguageModel(throwing: SelectionNotExpectedError())
        try await Self.withIndexedTool(selection: model.factory()) { tool, _ in
            // The tool call fails. The operation layer wraps the error of the engine, and the
            // cause is the selection error. The call gives no corrective text and no retrieval
            // result.
            await #expect {
                try await tool.call(
                    arguments: GeneratedContent(properties: ["op": "search code", "query": Self.searchText])
                )
            } throws: { error in
                guard case OperationError.executionFailed(let cause) = error else { return false }
                return cause is SelectionNotExpectedError
            }
        }
    }

    @Test
    func anInvalidGrepPatternGivesACorrectiveString() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(
                GeneratedContent(properties: ["op": "grep code", "pattern": "("])
            )
            let message = try ToolTest.decodedString(output)

            #expect(message.hasPrefix("The pattern is not a valid regular expression:"))
            #expect(message.hasSuffix("Correct the pattern, then try again."))
        }
    }

    @Test
    func anInvalidAstQueryGivesACorrectiveString() async throws {
        try await Self.withIndexedTool { tool, _ in
            let output = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "query ast", "language": Self.fixtureLanguage, "astQuery": "(not_a_valid_node_type @x)",
                ])
            )
            let message = try ToolTest.decodedString(output)

            #expect(message.hasPrefix("The AST query failed:"))
            #expect(message.hasSuffix("Correct the language or the query, then try again."))
        }
    }
}
