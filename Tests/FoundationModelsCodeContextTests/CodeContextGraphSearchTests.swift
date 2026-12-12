import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the search and analysis queries of the code graph of the
/// `codeContext` endpoint: `searchSymbols`, `searchCode`, `workspaceSymbols`,
/// `grep`, `findDuplicates`, `queryAst` and `blastRadius`, and the `total` of a
/// page.
///
/// The fixture is the fixture of ``CodeContextGraphTests``: `Greeter.greet()`
/// calls the free function `helper()`.
struct CodeContextGraphSearchTests {
    // MARK: - Constants

    /// The query that matches the three symbols of the fixture: `Greeter`,
    /// `Greeter.greet` and `helper` each contain the letter.
    private static let threeSymbolQuery = "e"

    /// The number of symbols that ``threeSymbolQuery`` matches.
    private static let threeSymbolCount = 3

    /// A query of `searchSymbols` with no plain word that each symbol of the
    /// fixture passes: the search gives each symbol that passes the filter,
    /// as a list.
    private static let everySymbolQuery = "path:\(CodeContextGraphTests.fixtureFile)"

    /// The free function that a test adds to the fixture file after the
    /// first search.
    private static let addedFunction = "farewell"

    /// The source of ``addedFunction``, after the fixture source.
    private static let addedSource = """
        func farewell() -> String {
            "bye"
        }
        """

    /// The line of the declaration of the method `greet`.
    private static let greetLine = 2

    /// The column of `func` on ``greetLine``, after the indent of four spaces.
    private static let greetFuncColumn = 5

    /// The column of the name `greet` on ``greetLine``.
    private static let greetNameColumn = 10

    /// The column of the name `helper` on ``CodeContextGraphTests/helperLine``.
    private static let helperNameColumn = 6

    /// The text of a free function that the duplicates fixture has two times,
    /// longer than the smallest chunk that `findDuplicates` compares.
    private static let copiedFunction = """
        func shared(values: [Int]) -> Int {
            let doubled = values.map { value in value * 2 }
            return doubled.reduce(0, +)
        }
        """

    /// The first file of the duplicates fixture.
    private static let firstCopyFile = "First.swift"

    /// The second file of the duplicates fixture.
    private static let secondCopyFile = "Second.swift"

    /// The duplicates fixture: two files that hold ``copiedFunction``.
    private static let copiesFiles = [
        GraphFixtureFile(path: firstCopyFile, source: copiedFunction),
        GraphFixtureFile(path: secondCopyFile, source: copiedFunction),
    ]

    /// The file of the git fixture that calls `helper()` of the fixture of
    /// ``CodeContextGraphTests``. Its name sorts after the fixture file, thus
    /// the index pass reads it after the chunks of `helper()` exist, and the
    /// tree-sitter layer resolves the call across the two files.
    private static let callerFile = "Usage.swift"

    /// The function of ``callerFile``.
    private static let callerName = "caller"

    /// The source of ``callerFile``.
    private static let callerSource = """
        func caller() -> String {
            helper()
        }
        """

    /// The git fixture: the fixture of ``CodeContextGraphTests`` and
    /// ``callerFile``, which calls its `helper()`, committed.
    private static let callerFiles = [
        GraphFixtureFile(path: CodeContextGraphTests.fixtureFile, source: CodeContextGraphTests.fixtureSource),
        GraphFixtureFile(path: callerFile, source: callerSource),
    ]

    /// The tree-sitter query of the name of each function of a Swift file.
    private static let functionNameQuery = "(function_declaration name: (simple_identifier) @name)"

    // MARK: - Total

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aPageOfTheSymbolsOfANameGivesTheCountOfTheWholeList() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "symbol(name: \"\(Self.threeSymbolQuery)\", first: 1) { total }", field: "symbol", on: graph)

            #expect(page["total"] as? Int == Self.threeSymbolCount)
        }
    }

    // MARK: - searchSymbols

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsGivesTheSymbolsThatMatchTheQuery() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"helper\") { items { name startLine } }", field: "searchSymbols", on: graph)

            #expect(Self.items(of: page).map { "\($0["name"] ?? "") \($0["startLine"] ?? "")" } == ["helper 7"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsWithAOneLetterWordFindsNoSymbol() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.threeSymbolQuery)\") { items { name } }", field: "searchSymbols",
                on: graph)

            #expect(Self.items(of: page).isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsReadsAKindTermOfTheQuery() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"kind:type\") { items { qualifiedName } }", field: "searchSymbols", on: graph)

            #expect(Self.items(of: page).compactMap { $0["qualifiedName"] as? String } == ["Greeter"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsWithAKindFilterGivesOnlyTheSymbolsOfThatKind() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", filter: \"kind:type\") { items { qualifiedName } }",
                field: "searchSymbols", on: graph)

            #expect(Self.items(of: page).compactMap { $0["qualifiedName"] as? String } == ["Greeter"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsWithAKindGivesOnlyTheSymbolsOfThatKind() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", kind: FUNCTION) { items { qualifiedName } }",
                field: "searchSymbols", on: graph)

            #expect(Self.items(of: page).compactMap { $0["qualifiedName"] as? String } == ["Greeter.greet", "helper"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsWithAKindAndAFilterGivesTheSymbolsThatPassBoth() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", filter: \"name:helper\", kind: TYPE) { total }",
                field: "searchSymbols", on: graph)

            #expect(page["total"] as? Int == 0)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsWithMaxResultsKeepsTheBestMatchesOfTheWholeList() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", maxResults: 2) { items { name } total }",
                field: "searchSymbols", on: graph)

            #expect(Self.items(of: page).count == 2)
            #expect(page["total"] as? Int == 2)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theSecondPageOfACappedSearchSymbolsHoldsTheRestOfTheCap() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let selection = "searchSymbols(query: \"\(Self.everySymbolQuery)\", maxResults: 2, first: 1"
            let first = try await Self.page(selection + ") { nextCursor }", field: "searchSymbols", on: graph)
            let cursor = try #require(first["nextCursor"] as? String)

            let second = try await Self.page(
                selection + ", after: \"\(cursor)\") { items { name } nextCursor }", field: "searchSymbols",
                on: graph)

            #expect(Self.items(of: second).count == 1)
            #expect(second["nextCursor"] == nil || second["nextCursor"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsGivesTheCountOfTheFilteredList() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", filter: \"kind:type\") { total }",
                field: "searchSymbols", on: graph)

            #expect(page["total"] as? Int == 1)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsGivesAFilterKeyThatNoSymbolHasInUnknownKeys() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", filter: \"kindd:function\") { unknownKeys }",
                field: "searchSymbols", on: graph)

            #expect(page["unknownKeys"] as? [String] == ["kindd"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsGivesInvalidQueryForAnEmptyQuery() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run("{ searchSymbols(query: \"\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_QUERY"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsGivesInvalidQueryForAFilterThatDoesNotParse() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ searchSymbols(query: \"helper\", filter: \"kind:function )\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_QUERY"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchSymbolsFindsASymbolThatTheIndexGainsAfterAnEarlierSearch() async throws {
        try await CodeContextGraphTests.withGraph { graph, context in
            let selection = "searchSymbols(query: \"\(Self.addedFunction)\") { items { name } }"
            _ = try await Self.page(selection, field: "searchSymbols", on: graph)
            try write(
                CodeContextGraphTests.fixtureSource + "\n" + Self.addedSource, to: CodeContextGraphTests.fixtureFile,
                in: context.rootDirectory)
            try await context.rebuildIndex(layer: .treeSitter)

            let page = try await Self.page(selection, field: "searchSymbols", on: graph)

            #expect(Self.items(of: page).compactMap { $0["name"] as? String } == [Self.addedFunction])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCursorOfSearchSymbolsGivesInvalidCursorInTheSymbolsOfAName() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", first: 1) { nextCursor }", field: "searchSymbols",
                on: graph)
            let cursor = try #require(page["nextCursor"] as? String)

            let response = try await CodeContextGraphTests.run(
                "{ symbol(name: \"\(Self.threeSymbolQuery)\", after: \"\(cursor)\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCursorOfOneSearchSymbolsQueryGivesInvalidCursorInAnother() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchSymbols(query: \"\(Self.everySymbolQuery)\", first: 1) { nextCursor }", field: "searchSymbols",
                on: graph)
            let cursor = try #require(page["nextCursor"] as? String)

            let response = try await CodeContextGraphTests.run(
                "{ searchSymbols(query: \"helper\", after: \"\(cursor)\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    // MARK: - searchCode

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchCodeGivesTheChunkOfTheQueryWithItsLines() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchCode(query: \"helper\") { items { path startLine endLine text } }", field: "searchCode",
                on: graph)

            let helper = try #require(
                Self.items(of: page).first { ($0["text"] as? String)?.hasPrefix("func helper") == true })
            let lines = "\(helper["path"] ?? "") \(helper["startLine"] ?? "")-\(helper["endLine"] ?? "")"
            #expect(lines == "\(CodeContextGraphTests.fixtureFile) 7-9")
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchCodeWithATopKOfOneRanksOneChunk() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchCode(query: \"helper\", topK: 1) { items { path } }", field: "searchCode", on: graph)

            #expect(Self.items(of: page).count == 1)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCursorOfASearchCodeGivesInvalidCursorForAnotherTopK() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchCode(query: \"helper\", first: 1) { nextCursor }", field: "searchCode", on: graph)
            let cursor = try #require(page["nextCursor"] as? String)

            let response = try await CodeContextGraphTests.run(
                "{ searchCode(query: \"helper\", topK: 2, after: \"\(cursor)\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCodeMatchHasItsFileAndTheSymbolThatHoldsIt() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "searchCode(query: \"helper\") { items { text file { path } symbol { qualifiedName } } }",
                field: "searchCode", on: graph)

            let helper = try #require(
                Self.items(of: page).first { ($0["text"] as? String)?.hasPrefix("func helper") == true })
            #expect(Self.edges(of: helper) == "\(CodeContextGraphTests.fixtureFile) helper")
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func searchCodeGivesNoTotal() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page("searchCode(query: \"helper\") { total }", field: "searchCode", on: graph)

            #expect(page["total"] is NSNull)
        }
    }

    // MARK: - workspaceSymbols

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func workspaceSymbolsGivesAnEmptyPageWhenNoLanguageServerRuns() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "workspaceSymbols(query: \"helper\") { items { name } total }", field: "workspaceSymbols", on: graph)

            #expect(Self.items(of: page).isEmpty && page["total"] as? Int == 0)
        }
    }

    // MARK: - grep

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func grepGivesTheLineAndTheColumnOfAMatchInsideItsChunk() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "grep(pattern: \"helper\\\\(\\\\)\") { items { line column } }", field: "grep", on: graph)

            #expect(Self.positions(of: page) == ["\(CodeContextGraphTests.callLine):16", "7:\(Self.helperNameColumn)"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func grepGivesTheColumnInTheFileOfAMatchOnTheFirstLineOfAnIndentedChunk() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page("grep(pattern: \"func greet\") { items { line column } }", field: "grep", on: graph)

            #expect(Self.positions(of: page) == ["\(Self.greetLine):\(Self.greetFuncColumn)"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func grepGivesTheTextOfTheLineOfTheMatch() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page("grep(pattern: \"func greet\") { items { text } }", field: "grep", on: graph)

            #expect(Self.items(of: page).compactMap { $0["text"] as? String } == ["    func greet() -> String {"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aGrepMatchHasItsFileAndTheSymbolThatHoldsIt() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "grep(pattern: \"return helper\") { items { file { path } symbol { qualifiedName } } }", field: "grep",
                on: graph)

            #expect(Self.items(of: page).map(Self.edges) == ["\(CodeContextGraphTests.fixtureFile) Greeter.greet"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func grepGivesTheCountOfEachMatch() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page("grep(pattern: \"helper\", first: 1) { total }", field: "grep", on: graph)

            #expect(page["total"] as? Int == 2)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func grepGivesInvalidPatternForAPatternThatDoesNotCompile() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run("{ grep(pattern: \"(\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_PATTERN"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aGrepCursorOfOnePatternGivesInvalidCursorForAnotherPattern() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page("grep(pattern: \"helper\", first: 1) { nextCursor }", field: "grep", on: graph)
            let cursor = try #require(page["nextCursor"] as? String)

            let response = try await CodeContextGraphTests.run(
                "{ grep(pattern: \"help\", after: \"\(cursor)\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    // MARK: - findDuplicates

    /// A smallest chunk that is larger than ``copiedFunction``.
    private static let chunkLargerThanTheCopies = 10_000

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func findDuplicatesComparesOnlyTheChunksFromTheMinChunkBytes() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { graph, _, _ in
            let page = try await Self.page(
                "findDuplicates(minChunkBytes: \(Self.chunkLargerThanTheCopies)) { items { a { path } } }",
                field: "findDuplicates", on: graph)

            #expect(Self.items(of: page).isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func findDuplicatesGivesEachPairOfCopiesOneTime() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { graph, _, _ in
            let page = try await Self.page(
                "findDuplicates { items { a { path } b { path } } }", field: "findDuplicates", on: graph)

            let pairs = Self.items(of: page).map { pair in
                [pair["a"], pair["b"]].compactMap { ($0 as? [String: Any])?["path"] as? String }.sorted()
            }
            #expect(pairs == [[Self.firstCopyFile, Self.secondCopyFile]])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDuplicateHasTheFileAndTheSymbolOfEachCopy() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { graph, _, _ in
            let page = try await Self.page(
                "findDuplicates { items { a { file { path } symbol { qualifiedName } } } }", field: "findDuplicates", on: graph)

            let copy = try #require(Self.items(of: page).first?["a"] as? [String: Any])
            #expect(Self.edges(of: copy).hasSuffix(" shared"))
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func findDuplicatesGivesNoTotal() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.copiesFiles) { graph, _, _ in
            let page = try await Self.page("findDuplicates { total }", field: "findDuplicates", on: graph)

            #expect(page["total"] is NSNull)
        }
    }

    // MARK: - queryAst

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func queryAstGivesTheStartOfEachMatch() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "queryAst(language: \"swift\", query: \"\(Self.functionNameQuery)\") { items { startLine startColumn } }",
                field: "queryAst", on: graph)

            #expect(
                Self.positions(of: page, line: "startLine", column: "startColumn") == [
                    "\(Self.greetLine):\(Self.greetNameColumn)", "7:\(Self.helperNameColumn)",
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func queryAstGivesTheTextAndTheCapturesOfAMatch() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "queryAst(language: \"swift\", query: \"\(Self.functionNameQuery)\") { items { text captures } }",
                field: "queryAst", on: graph)

            let match = try #require(Self.items(of: page).last)
            let captures = try #require(match["captures"] as? [[String: Any]])
            #expect(match["text"] as? String == "helper")
            #expect(captures.map { "\($0["name"] ?? "") \($0["text"] ?? "") \($0["startLine"] ?? "")" } == ["name helper 7"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anAstMatchHasItsFileAndTheSymbolThatHoldsIt() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "queryAst(language: \"swift\", query: \"\(Self.functionNameQuery)\") { items { file { path } symbol { qualifiedName } } }",
                field: "queryAst", on: graph)

            #expect(
                Self.items(of: page).map(Self.edges) == [
                    "\(CodeContextGraphTests.fixtureFile) Greeter.greet", "\(CodeContextGraphTests.fixtureFile) helper",
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func queryAstGivesInvalidAstQueryForAQueryThatDoesNotCompile() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ queryAst(language: \"swift\", query: \"(no_such_node\") { total } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_AST_QUERY"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func queryAstWithAPathOfAnotherFileGivesNoMatch() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let page = try await Self.page(
                "queryAst(language: \"swift\", query: \"\(Self.functionNameQuery)\", path: \"Other.swift\") { total }",
                field: "queryAst", on: graph)

            #expect(page["total"] as? Int == 0)
        }
    }

    // MARK: - blastRadius

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusOfASymbolGivesTheSymbolsThatCallIt() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let radius = try await Self.blastRadius(
                "blastRadius(paths: [\"\(CodeContextGraphTests.fixtureFile)\"], symbol: \"helper\") { symbols { qualifiedName } }",
                on: graph)

            let symbols = try #require(radius["symbols"] as? [[String: Any]])
            #expect(symbols.compactMap { $0["qualifiedName"] as? String } == ["Greeter.greet"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusOfASymbolGivesEachFileWithItsHopFileAndSymbol() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let radius = try await Self.blastRadius(
                "blastRadius(paths: [\"\(CodeContextGraphTests.fixtureFile)\"], symbol: \"helper\") { files { path hops file { path } symbol { qualifiedName } } }",
                on: graph)

            let files = try #require(radius["files"] as? [[String: Any]])
            #expect(
                files.map { "\($0["path"] ?? "") \($0["hops"] ?? "") \(Self.edges(of: $0))" } == [
                    "\(CodeContextGraphTests.fixtureFile) 1 \(CodeContextGraphTests.fixtureFile) Greeter.greet"
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusOfAGlobGivesTheCallersInOtherFiles() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.callerFiles, committed: true) { graph, _, _ in
            let radius = try await Self.blastRadius(
                "blastRadius(paths: [\"Gree*.swift\"]) { symbols { qualifiedName } }", on: graph)

            let names = try Self.qualifiedNames(of: radius)
            #expect(names == [Self.callerName])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusOfTheWorkingScopeGivesTheCallersOfAChangedFile() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.callerFiles, committed: true) { graph, _, workspace in
            try write(
                CodeContextGraphTests.fixtureSource + "\n// changed\n", to: CodeContextGraphTests.fixtureFile,
                in: workspace.root)

            let radius = try await Self.blastRadius(
                "blastRadius(scope: \"working\") { symbols { qualifiedName } }", on: graph)

            let names = try Self.qualifiedNames(of: radius)
            #expect(names == [Self.callerName])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusOfACommitScopeGivesTheCallersOfAFileThatTheCommitChanged() async throws {
        try await CodeContextGraphTests.withGraph(files: Self.callerFiles, committed: true) { graph, _, workspace in
            let firstCommit = try #require(workspace.commit)
            try write(
                CodeContextGraphTests.fixtureSource + "\n// changed\n", to: CodeContextGraphTests.fixtureFile,
                in: workspace.root)
            _ = try GitFixture.commitAll(in: workspace.root, message: "change")

            let radius = try await Self.blastRadius(
                "blastRadius(scope: \"\(firstCommit)\") { symbols { qualifiedName } }", on: graph)

            let names = try Self.qualifiedNames(of: radius)
            #expect(names == [Self.callerName])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusWithASymbolAndAGlobGivesInvalidTarget() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ blastRadius(paths: [\"*.swift\"], symbol: \"helper\") { files { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_TARGET"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusWithPathsAndAScopeGivesInvalidTarget() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ blastRadius(paths: [\"\(CodeContextGraphTests.fixtureFile)\"], scope: \"working\") { files { path } } }",
                on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_TARGET"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusWithNoPathAndNoScopeGivesInvalidTarget() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run("{ blastRadius { files { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_TARGET"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusWithASymbolAndAScopeGivesInvalidTarget() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ blastRadius(scope: \"working\", symbol: \"helper\") { files { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_TARGET"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func blastRadiusGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ blastRadius(paths: [\"../Greeter.swift\"]) { files { path } } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_PATH"])
        }
    }

    // MARK: - Helpers

    /// Runs one root field and reads its object.
    ///
    /// - Parameters:
    ///   - selection: The field with its arguments and its selection.
    ///   - field: The name of the root field.
    ///   - graph: The endpoint.
    /// - Returns: The object of the field.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func page(_ selection: String, field: String, on graph: CodeContextGraph) async throws -> [String: Any] {
        try #require(try await CodeContextGraphTests.data(of: "{ \(selection) }", on: graph)[field] as? [String: Any])
    }

    /// Runs one `blastRadius` field and reads its object.
    ///
    /// - Parameters:
    ///   - selection: The field with its arguments and its selection.
    ///   - graph: The endpoint.
    /// - Returns: The `BlastRadius` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func blastRadius(_ selection: String, on graph: CodeContextGraph) async throws -> [String: Any] {
        try await page(selection, field: "blastRadius", on: graph)
    }

    /// Reads the qualified name of each symbol of a `BlastRadius` object.
    ///
    /// - Parameter radius: The object, with `symbols { qualifiedName }`.
    /// - Returns: The names, in the order of the walk.
    /// - Throws: A failure of `#require` when the object has no symbols.
    private static func qualifiedNames(of radius: [String: Any]) throws -> [String] {
        try #require(radius["symbols"] as? [[String: Any]]).compactMap { $0["qualifiedName"] as? String }
    }

    /// Reads the items of a page.
    ///
    /// - Parameter page: The page object.
    /// - Returns: The items, or no item when the page has none.
    private static func items(of page: [String: Any]) -> [[String: Any]] {
        page["items"] as? [[String: Any]] ?? []
    }

    /// Gives the line and the column of each item of a page, as
    /// `<line>:<column>`.
    ///
    /// - Parameters:
    ///   - page: The page object.
    ///   - line: The key of the line.
    ///   - column: The key of the column.
    /// - Returns: The positions, in the order of the page.
    private static func positions(
        of page: [String: Any], line: String = "line", column: String = "column"
    ) -> [String] {
        items(of: page).map { "\($0[line] ?? ""):\($0[column] ?? "")" }
    }

    /// Gives the path of the `file` edge and the qualified name of the
    /// `symbol` edge of an object, as `<path> <qualifiedName>`.
    ///
    /// - Parameter object: The object, with `file { path }` and
    ///   `symbol { qualifiedName }`.
    /// - Returns: The two edges.
    private static func edges(of object: [String: Any]) -> String {
        let path = (object["file"] as? [String: Any])?["path"] as? String ?? ""
        let symbol = (object["symbol"] as? [String: Any])?["qualifiedName"] as? String ?? ""
        return "\(path) \(symbol)"
    }
}
