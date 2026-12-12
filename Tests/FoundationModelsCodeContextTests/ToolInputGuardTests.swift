import Foundation
import FoundationModels
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the checks that a model-sent count and a model-sent path get in the
/// tools and in the `codeContext` endpoint, with one rule for both surfaces:
/// a count below 1 gives `INVALID_PAGE_SIZE` before the count reaches a
/// `prefix`, and a path is read as the endpoint reads it (relative to the
/// session folder, or absolute in it, else `INVALID_PATH`).
struct ToolInputGuardTests {
    // MARK: - Constants

    /// The counts below 1 that a model can send: a negative count, and zero.
    private static let countsBelowOne = [-1, 0]

    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Greeter.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// The source of the fixture. The free function `helper()` is on line 7.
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

    /// The line of `helper()` in the fixture.
    private static let helperLine = 7

    /// The 1-based column of `helper` on its line in the fixture.
    private static let helperColumn = 6

    /// The language of the fixture.
    private static let fixtureLanguage = "swift"

    /// An S-expression query that matches each function declaration.
    private static let astQuery = "(function_declaration) @function"

    /// The code of a count below 1.
    private static let invalidPageSize = "INVALID_PAGE_SIZE"

    /// The code of a path that is not in the session folder.
    private static let invalidPath = "INVALID_PATH"

    /// A path that no session folder holds.
    private static let outsidePath = "/no/such/folder/Greeter.swift"

    /// The text of a function that the copies fixture holds three times.
    private static let copiedFunction = """
        func shared(values: [Int]) -> Int {
            let doubled = values.map { value in value * 2 }
            return doubled.reduce(0, +)
        }
        """

    /// The files of the copies fixture: three files with one copied function,
    /// so the engine finds three pairs, and gives six pairs from its six
    /// group entries.
    private static let copiesFiles = ["First.swift", "Second.swift", "Third.swift"].map { path in
        GraphFixtureFile(path: path, source: copiedFunction)
    }

    /// The number of pairs of the copies fixture, each one time.
    private static let copiesPairCount = 3

    /// A size of the page that is less than the pairs of the copies fixture.
    private static let cappedPairCount = 2

    // MARK: - Helpers

    /// Indexes the fixture, makes the tool of the search operations, and
    /// gives the tool and the `CodeContext` to `body`.
    private static func withSearchTool(
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await ToolTest.withIndexedTool(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension,
            make: ToolTest.fusing(markSet: ToolTest.searchMarkSet), body)
    }

    /// Indexes the fixture, makes the tool of the navigation operations, and
    /// gives the tool and the `CodeContext` to `body`.
    private static func withNavigationTool(
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await ToolTest.withIndexedTool(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension,
            make: ToolTest.fusing(markSet: ToolTest.navigationMarkSet), body)
    }

    /// Reads the `code` of a coded tool answer.
    ///
    /// - Parameter output: The JSON text that a tool call gave.
    /// - Returns: The code, or `nil` when the answer is not a coded answer.
    private static func code(of output: String) -> String? {
        (try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])?["code"] as? String
    }

    /// Calls a tool and reads the code of its answer.
    private static func code(
        of content: GeneratedContent, on tool: OperationTool<CodeContextToolContext>
    ) async throws -> String? {
        code(of: try await tool.perform(content))
    }

    /// Expects the code of the answer of a tool call.
    private static func expectCode(
        _ expected: String, of content: GeneratedContent, on tool: OperationTool<CodeContextToolContext>
    ) async throws {
        let answered = try await Self.code(of: content, on: tool)
        #expect(answered == expected, "arguments: \(content.jsonString)")
    }

    /// The absolute path of the fixture file in the session folder.
    private static func absoluteFixturePath(of context: CodeContext<FakeLanguageServerConnection>) -> String {
        context.rootDirectory.appendingPathComponent(fixtureFile).path
    }

    // MARK: - A count below 1 in the tools

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func findDuplicatesGivesInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await Self.withSearchTool { tool, _ in
            let spellings = [
                GeneratedContent(properties: ["op": "find duplicates", "maxResults": count]),
                GeneratedContent(properties: ["op": "find duplicates", "first": count]),
            ]
            for content in spellings {
                try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
            }
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func findDuplicatesGivesInvalidPageSizeForCopiesPerChunkBelowOne(count: Int) async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: ["op": "find duplicates", "maxPerChunk": count])

            try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func queryAstGivesInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await Self.withSearchTool { tool, _ in
            let spellings = [
                GeneratedContent(properties: [
                    "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery, "maxResults": count,
                ]),
                GeneratedContent(properties: [
                    "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                    "file": Self.fixtureFile, "first": count,
                ]),
            ]
            for content in spellings {
                try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
            }
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func searchSymbolsGivesInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await Self.withSearchTool { tool, _ in
            let spellings = [
                GeneratedContent(properties: ["op": "search symbols", "query": "greet", "maxResults": count]),
                GeneratedContent(properties: [
                    "op": "search symbols", "query": "greet", "filter": "kind:method", "max": count,
                ]),
            ]
            for content in spellings {
                try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
            }
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func searchCodeGivesInvalidPageSizeForATopKBelowOne(count: Int) async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: ["op": "search code", "query": "hello", "topK": count])

            try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func getSymbolAndGrepCodeGiveInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await Self.withSearchTool { tool, _ in
            let spellings = [
                GeneratedContent(properties: ["op": "get symbol", "query": "greet", "maxResults": count]),
                GeneratedContent(properties: ["op": "grep code", "pattern": "helper", "limit": count]),
            ]
            for content in spellings {
                try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
            }
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func workspaceSymbolGivesInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await Self.withNavigationTool { tool, _ in
            let spellings = [
                GeneratedContent(properties: ["op": "search workspace_symbol", "query": "greet", "maxResults": count]),
                GeneratedContent(properties: ["op": "search workspace_symbol", "query": "greet", "first": count]),
            ]
            for content in spellings {
                try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
            }
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func referencesAndImplementationsGiveInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await Self.withNavigationTool { tool, _ in
            let spellings = [
                GeneratedContent(properties: [
                    "op": "get references", "file": Self.fixtureFile, "line": Self.helperLine, "maxResults": count,
                ]),
                GeneratedContent(properties: [
                    "op": "get implementations", "file": Self.fixtureFile, "line": Self.helperLine, "first": count,
                ]),
            ]
            for content in spellings {
                try await Self.expectCode(Self.invalidPageSize, of: content, on: tool)
            }
        }
    }

    // MARK: - A count below 1 in the endpoint

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func theEndpointGivesInvalidPageSizeForATopKBelowOne(count: Int) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ searchCode(query: \"hello\", topK: \(count)) { items { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == [Self.invalidPageSize])
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func theEndpointGivesInvalidPageSizeForCopiesPerChunkBelowOne(count: Int) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ findDuplicates(maxPerChunk: \(count)) { items { a { path } } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == [Self.invalidPageSize])
        }
    }

    @Test(arguments: ToolInputGuardTests.countsBelowOne)
    func theEndpointGivesInvalidPageSizeForAMaximumBelowOne(count: Int) async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ searchSymbols(query: \"greet\", maxResults: \(count)) { items { name } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == [Self.invalidPageSize])
        }
    }

    // MARK: - A path in the tools and in the endpoint

    @Test
    func queryAstReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withSearchTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                    "file": Self.fixtureFile,
                ]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                    "file": Self.absoluteFixturePath(of: context),
                ]))

            #expect(absolute == relative)
        }
    }

    @Test
    func queryAstGivesInvalidPathForAPathOutsideTheFolderInTheTool() async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: [
                "op": "query ast", "language": Self.fixtureLanguage, "astQuery": Self.astQuery,
                "file": Self.outsidePath,
            ])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func queryAstGivesInvalidPathForAPathOutsideTheFolderInTheEndpoint() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ queryAst(language: \"swift\", query: \"\(Self.astQuery)\", path: \"\(Self.outsidePath)\") { items { path } } }",
                on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == [Self.invalidPath])
        }
    }

    @Test
    func blastRadiusReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withSearchTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.fixtureFile]]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.absoluteFixturePath(of: context)]]))

            #expect(absolute == relative)
        }
    }

    @Test
    func blastRadiusGivesInvalidPathForAPathOutsideTheFolderInTheTool() async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.outsidePath]])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func blastRadiusGivesInvalidPathForAPathOutsideTheFolderInTheEndpoint() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ blastRadius(paths: [\"\(Self.outsidePath)\"]) { files { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == [Self.invalidPath])
        }
    }

    @Test
    func blastRadiusTakesSeveralPathsLikeTheEndpoint() async throws {
        try await Self.withSearchTool { tool, context in
            let both = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get blastradius", "file": [Self.fixtureFile, Self.absoluteFixturePath(of: context)],
                ]))
            let one = try await tool.perform(
                GeneratedContent(properties: ["op": "get blastradius", "path": [Self.fixtureFile]]))

            #expect(both == one)
        }
    }

    @Test
    func listSymbolGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: ["op": "list symbol", "file": Self.outsidePath])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func listSymbolReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withSearchTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: ["op": "list symbol", "file": Self.fixtureFile]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: ["op": "list symbol", "file": Self.absoluteFixturePath(of: context)]))

            #expect(absolute == relative)
        }
    }

    @Test
    func findDuplicatesGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: ["op": "find duplicates", "file": Self.outsidePath])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func aPositionOperationGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await Self.withNavigationTool { tool, _ in
            let content = GeneratedContent(properties: [
                "op": "get hover", "file": Self.outsidePath, "line": Self.helperLine,
            ])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func aPositionOperationReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withNavigationTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get definition", "file": Self.fixtureFile, "line": 3, "character": 16,
                ]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get definition", "file": Self.absoluteFixturePath(of: context), "line": 3, "character": 16,
                ]))

            #expect(absolute == relative)
        }
    }

    @Test
    func codeActionsGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await Self.withNavigationTool { tool, _ in
            let content = GeneratedContent(properties: [
                "op": "get code_actions", "file": Self.outsidePath, "startLine": Self.helperLine, "startCharacter": 1,
                "endLine": Self.helperLine, "endCharacter": 2,
            ])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func diagnosticsOfAFileGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await Self.withNavigationTool { tool, _ in
            let content = GeneratedContent(properties: ["op": "get diagnostics", "scope": "file", "file": Self.outsidePath])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    // MARK: - A path inside another parameter

    /// The locator of `helper` in the fixture, with a file as given.
    private static func helperLocator(file: String) -> String {
        "\(file):\(helperLine):\(helperColumn)"
    }

    @Test
    func callgraphReadsAnAbsolutePathOfTheLocatorLikeARelativePath() async throws {
        try await Self.withSearchTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get callgraph", "symbol": Self.helperLocator(file: Self.fixtureFile),
                ]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get callgraph", "symbol": Self.helperLocator(file: Self.absoluteFixturePath(of: context)),
                ]))

            #expect(relative.contains("\"name\":\"helper\""), "output: \(relative)")
            #expect(absolute == relative)
        }
    }

    @Test
    func callgraphGivesInvalidPathForALocatorOutsideTheFolder() async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: [
                "op": "get callgraph", "symbol": Self.helperLocator(file: Self.outsidePath),
            ])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func grepCodeReadsAnAbsoluteGlobInTheFolderLikeARelativeGlob() async throws {
        try await Self.withSearchTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: ["op": "grep code", "pattern": "helper", "glob": "*.swift"]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "grep code", "pattern": "helper",
                    "glob": context.rootDirectory.appendingPathComponent("*.swift").path,
                ]))

            #expect(relative.contains(Self.fixtureFile), "output: \(relative)")
            #expect(absolute == relative)
        }
    }

    @Test
    func grepCodeGivesInvalidPathForAGlobOutsideTheFolderInTheTool() async throws {
        try await Self.withSearchTool { tool, _ in
            let content = GeneratedContent(properties: [
                "op": "grep code", "pattern": "helper", "glob": "/no/such/folder/*.swift",
            ])

            try await Self.expectCode(Self.invalidPath, of: content, on: tool)
        }
    }

    @Test
    func grepGivesInvalidPathForAGlobOutsideTheFolderInTheEndpoint() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ grep(pattern: \"helper\", glob: \"/no/such/folder/*.swift\") { items { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == [Self.invalidPath])
        }
    }

    @Test
    func grepReadsAnAbsoluteGlobInTheFolderLikeARelativeGlobInTheEndpoint() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            let absolute = context.rootDirectory.appendingPathComponent("*.swift").path
            let relative = try await CodeContextGraphTests.data(
                of: "{ grep(pattern: \"helper\", glob: \"*.swift\") { items { path line } } }", on: graph)
            let answered = try await CodeContextGraphTests.data(
                of: "{ grep(pattern: \"helper\", glob: \"\(absolute)\") { items { path line } } }", on: graph)

            #expect(NSDictionary(dictionary: answered).isEqual(to: relative))
        }
    }

    @Test
    func findDuplicatesReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withSearchTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: ["op": "find duplicates", "file": Self.fixtureFile]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: ["op": "find duplicates", "file": Self.absoluteFixturePath(of: context)]))

            #expect(absolute == relative)
        }
    }

    /// The call of `get code_actions` over the first characters of `helper`.
    private static func codeActionsCall(file: String) -> GeneratedContent {
        GeneratedContent(properties: [
            "op": "get code_actions", "file": file, "startLine": helperLine, "startCharacter": 1,
            "endLine": helperLine, "endCharacter": 2,
        ])
    }

    @Test
    func codeActionsReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withNavigationTool { tool, context in
            let relative = try await tool.perform(Self.codeActionsCall(file: Self.fixtureFile))
            let absolute = try await tool.perform(Self.codeActionsCall(file: Self.absoluteFixturePath(of: context)))

            #expect(absolute == relative)
        }
    }

    @Test
    func diagnosticsOfAFileReadsAnAbsolutePathInTheFolderLikeARelativePath() async throws {
        try await Self.withNavigationTool { tool, context in
            let relative = try await tool.perform(
                GeneratedContent(properties: ["op": "get diagnostics", "scope": "file", "file": Self.fixtureFile]))
            let absolute = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get diagnostics", "scope": "file", "file": Self.absoluteFixturePath(of: context),
                ]))

            #expect(absolute == relative)
        }
    }

    // MARK: - A bare string for a list parameter

    /// Each spelling of the parameter `paths` of `get blastradius`.
    private static let pathsSpellings = ["file", "path", "paths", "filePath", "filename"]

    /// Each spelling of the op `get blastradius` that the forgiving resolver
    /// matches.
    private static let blastRadiusOpSpellings = ["blastradius get", "get_blastradius", "Get BlastRadius"]

    @Test
    func blastRadiusTakesABareStringLikeAOneElementList() async throws {
        try await Self.withSearchTool { tool, _ in
            let list = try await tool.perform(
                GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.fixtureFile]]))
            for spelling in Self.pathsSpellings {
                let bare = try await tool.perform(
                    GeneratedContent(properties: ["op": "get blastradius", spelling: Self.fixtureFile]))

                #expect(bare == list, "spelling: \(spelling)")
            }
        }
    }

    @Test
    func blastRadiusTakesABareStringThroughCall() async throws {
        try await Self.withSearchTool { tool, _ in
            let list = try await tool.call(
                arguments: GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.fixtureFile]]))
            for spelling in Self.pathsSpellings {
                let bare = try await tool.call(
                    arguments: GeneratedContent(properties: ["op": "get blastradius", spelling: Self.fixtureFile]))

                #expect(bare == list, "spelling: \(spelling)")
            }
        }
    }

    @Test
    func blastRadiusTakesABareStringForEachSpellingOfTheOp() async throws {
        try await Self.withSearchTool { tool, _ in
            let list = try await tool.perform(
                GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.fixtureFile]]))
            let listThroughCall = try await tool.call(
                arguments: GeneratedContent(properties: ["op": "get blastradius", "paths": [Self.fixtureFile]]))
            for spelling in Self.blastRadiusOpSpellings {
                let viaPerform = try await tool.perform(
                    GeneratedContent(properties: ["op": spelling, "file": Self.fixtureFile]))
                let viaCall = try await tool.call(
                    arguments: GeneratedContent(properties: ["op": spelling, "file": Self.fixtureFile]))

                #expect(viaPerform == list, "perform, op: \(spelling)")
                #expect(viaCall == listThroughCall, "call, op: \(spelling)")
            }
        }
    }

    @Test
    func grepCodeTakesABareStringForTheLanguages() async throws {
        try await Self.withSearchTool { tool, _ in
            let list = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "grep code", "pattern": "helper", "languages": [Self.fixtureLanguage],
                ]))
            for spelling in ["languages", "extensions", "langs"] {
                let bare = try await tool.perform(
                    GeneratedContent(properties: ["op": "grep code", "pattern": "helper", spelling: Self.fixtureLanguage]))

                #expect(bare == list, "spelling: \(spelling)")
            }
        }
    }

    /// The call of `get code_actions` with the kinds to keep under one
    /// spelling of the parameter.
    private static func codeActionsCall(
        only: any ConvertibleToGeneratedContent, spelling: String
    ) -> GeneratedContent {
        GeneratedContent(properties: [
            "op": "get code_actions", "file": fixtureFile, "startLine": helperLine, "startCharacter": 1,
            "endLine": helperLine, "endCharacter": 2, spelling: only,
        ])
    }

    @Test
    func codeActionsTakesABareStringForTheKinds() async throws {
        try await Self.withNavigationTool { tool, _ in
            let list = try await tool.perform(Self.codeActionsCall(only: ["quickfix"], spelling: "only"))
            for spelling in ["only", "kinds", "actionKinds"] {
                let bare = try await tool.perform(Self.codeActionsCall(only: "quickfix", spelling: spelling))

                #expect(bare == list, "spelling: \(spelling)")
            }
        }
    }

    // MARK: - The pairs of find duplicates

    /// Counts the pairs of the answer of the tool `find duplicates`.
    private static func pairCount(ofToolAnswer output: String) throws -> Int {
        let answer = try #require(try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
        let groups = try #require(answer["groups"] as? [[String: Any]])
        return groups.reduce(0) { total, group in total + ((group["duplicates"] as? [Any])?.count ?? 0) }
    }

    /// Counts the pairs of the field `findDuplicates`.
    private static func pairCount(ofField first: Int, on graph: CodeContextGraph) async throws -> Int {
        let data = try await CodeContextGraphTests.data(
            of: "{ findDuplicates(first: \(first)) { items { a { path } } } }", on: graph)
        let page = try #require(data["findDuplicates"] as? [String: Any])
        return try #require(page["items"] as? [Any]).count
    }

    @Test
    func theToolGivesEachPairOfCopiesOneTime() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { _, context, _ in
            let tool = try ToolTest.fusing(markSet: ToolTest.searchMarkSet)(CodeContextToolContext(operating: context))
            let output = try await tool.perform(GeneratedContent(properties: ["op": "find duplicates"]))

            #expect(try Self.pairCount(ofToolAnswer: output) == Self.copiesPairCount)
        }
    }

    @Test
    func theToolAndTheFieldGiveTheSameCountOfPairsForTheSameFirst() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { graph, context, _ in
            let tool = try ToolTest.fusing(markSet: ToolTest.searchMarkSet)(CodeContextToolContext(operating: context))
            let spellings = ["first", "maxResults"]
            for spelling in spellings {
                let output = try await tool.perform(
                    GeneratedContent(properties: ["op": "find duplicates", spelling: Self.cappedPairCount]))

                #expect(try Self.pairCount(ofToolAnswer: output) == Self.cappedPairCount, "spelling: \(spelling)")
            }
            #expect(try await Self.pairCount(ofField: Self.cappedPairCount, on: graph) == Self.cappedPairCount)
        }
    }

    @Test
    func theFirstPairsOfTheToolAreTheFirstPairsOfTheField() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { graph, context, _ in
            let tool = try ToolTest.fusing(markSet: ToolTest.searchMarkSet)(CodeContextToolContext(operating: context))
            let output = try await tool.perform(
                GeneratedContent(properties: ["op": "find duplicates", "first": Self.cappedPairCount]))
            let answer = try #require(try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
            let groups = try #require(answer["groups"] as? [[String: Any]])
            let toolPairs = groups.flatMap { group -> [String] in
                let source = ((group["source"] as? [String: Any])?["filePath"] as? String) ?? ""
                return ((group["duplicates"] as? [[String: Any]]) ?? []).map { copy in
                    [source, ((copy["chunk"] as? [String: Any])?["filePath"] as? String) ?? ""].sorted().joined(separator: "|")
                }
            }
            let data = try await CodeContextGraphTests.data(
                of: "{ findDuplicates(first: \(Self.cappedPairCount)) { items { a { path } b { path } } } }", on: graph)
            let items = try #require((data["findDuplicates"] as? [String: Any])?["items"] as? [[String: Any]])
            let fieldPairs = items.map { item in
                [(item["a"] as? [String: Any])?["path"] as? String ?? "", (item["b"] as? [String: Any])?["path"] as? String ?? ""]
                    .sorted().joined(separator: "|")
            }

            #expect(toolPairs == fieldPairs)
        }
    }

    // MARK: - The cap of search workspace_symbol

    /// An answer of the language servers with three symbols, in an order.
    private static let workspaceAnswer = WorkspaceSymbolsResult(
        symbols: ["alpha", "beta", "gamma"].map { name in
            WorkspaceSymbolInfo(
                name: name, kind: .function, filePath: fixtureFile,
                range: LSPRange(start: Position(line: 0, character: 0), end: Position(line: 1, character: 0)),
                containerName: nil)
        },
        notSupportedReason: nil)

    /// A cap that is less than the symbols of ``workspaceAnswer``.
    private static let cappedSymbolCount = 2

    @Test
    func theCapKeepsTheFirstSymbolsOfTheAnswer() {
        let capped = SearchWorkspaceSymbolOperation.capped(Self.workspaceAnswer, to: Self.cappedSymbolCount)

        #expect(capped.symbols.map(\.name) == ["alpha", "beta"])
    }

    @Test
    func noCapKeepsEachSymbolOfTheAnswer() {
        let capped = SearchWorkspaceSymbolOperation.capped(Self.workspaceAnswer, to: nil)

        #expect(capped.symbols.map(\.name) == ["alpha", "beta", "gamma"])
    }

    @Test
    func theCapKeepsTheReasonOfTheAnswer() {
        let answer = WorkspaceSymbolsResult(symbols: Self.workspaceAnswer.symbols, notSupportedReason: "no server")

        #expect(SearchWorkspaceSymbolOperation.capped(answer, to: 1).notSupportedReason == "no server")
    }

    @Test
    func aMaximumOfOneGivesTheToolAnswerOfTheEngine() async throws {
        try await Self.withNavigationTool { tool, context in
            let expected = try TestJSON.encodedText(try await context.workspaceSymbols(query: "greet"))
            let output = try await tool.perform(
                GeneratedContent(properties: ["op": "search workspace_symbol", "query": "greet", "first": 1]))

            #expect(output == expected)
        }
    }
}
