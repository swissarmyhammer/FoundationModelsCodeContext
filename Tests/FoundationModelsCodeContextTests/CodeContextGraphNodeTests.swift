import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the nodes of the code graph of the `codeContext` endpoint: the
/// `CodeFile` node, the `Symbol` node and its edges, the edges of `Location`,
/// `file(path:)`, and the pages of `symbol(name:first:after:)`.
///
/// The fixture is the fixture of ``CodeContextGraphTests``: `Greeter.greet()`
/// calls the free function `helper()`.
extension CodeContextGraphTests {
    // MARK: - Constants

    /// The query that matches three symbols of the fixture: `Greeter`,
    /// `Greeter.greet` and `helper` each contain the letter.
    private static let threeSymbolQuery = "e"

    /// The number of symbols that ``threeSymbolQuery`` matches.
    private static let threeSymbolCount = 3

    /// Another query that matches the same three symbols: `Greeter`,
    /// `Greeter.greet` and `helper` each contain the letter. The id of each
    /// cursor of ``threeSymbolQuery`` is thus in its list too, so only the
    /// list of the cursor refuses it.
    private static let otherThreeSymbolQuery = "r"

    /// The 0-based lines of `struct Greeter`, from its declaration to its
    /// closing brace.
    private static let greeterLines = 0...4

    /// The 0-based lines of the method `Greeter.greet()`.
    private static let greetLines = 1...3

    /// The 0-based lines of the free function `helper()`.
    private static let helperLines = 6...8

    // MARK: - CodeFile

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileGivesThePathOfAnIndexedFile() async throws {
        try await Self.withGraph { graph, _ in
            let file = try await Self.file(of: "file(path: \"\(Self.fixtureFile)\") { path }", on: graph)

            #expect(file["path"] as? String == Self.fixtureFile)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileGivesTheLanguageOfTheFile() async throws {
        try await Self.withGraph { graph, _ in
            let file = try await Self.file(of: "file(path: \"\(Self.fixtureFile)\") { language }", on: graph)

            #expect(file["language"] as? String == SwiftLanguage.name)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileGivesTheOutlineOfTheFileInSourceOrder() async throws {
        try await Self.withGraph { graph, _ in
            let file = try await Self.file(of: "file(path: \"\(Self.fixtureFile)\") { symbols { name } }", on: graph)

            let names = try #require(file["symbols"] as? [[String: Any]]).compactMap { $0["name"] as? String }
            #expect(names == ["Greeter", "greet", "helper"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileGivesTheRelativePathForAnAbsolutePathInTheFolder() async throws {
        try await Self.withGraph { graph, context in
            let path = context.rootDirectory.appending(path: Self.fixtureFile).path

            let file = try await Self.file(of: "file(path: \"\(path)\") { path }", on: graph)

            #expect(file["path"] as? String == Self.fixtureFile)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileGivesNullForAPathThatTheIndexDoesNotKnow() async throws {
        try await Self.withGraph { graph, _ in
            let data = try await Self.data(of: "{ file(path: \"Missing.swift\") { path } }", on: graph)

            #expect(data["file"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileGivesInvalidPathForAPathOutsideTheFolder() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run("{ file(path: \"../\(Self.fixtureFile)\") { path } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_PATH"])
        }
    }

    // MARK: - Symbol

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func symbolGivesTheSymbolOfTheName() async throws {
        try await Self.withGraph { graph, _ in
            let items = try await Self.symbolItems(of: "symbol(name: \"helper\") { items { name startLine } }", on: graph)

            #expect(items.map { "\($0["name"] ?? "") \($0["startLine"] ?? "")" } == ["helper \(Self.helperLine)"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsQualifiedName() async throws {
        try await Self.withGraph { graph, _ in
            let items = try await Self.symbolItems(of: "symbol(name: \"greet\") { items { qualifiedName } }", on: graph)

            #expect(items.compactMap { $0["qualifiedName"] as? String } == ["Greeter.greet"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasTheSameIDFromTheOutlineAndFromItsName() async throws {
        try await Self.withGraph { graph, _ in
            let named = try await Self.symbolItems(of: "symbol(name: \"greet\") { items { id } }", on: graph)
            let outline = try await Self.outline(of: Self.fixtureFile, selecting: "name id", on: graph)

            let outlineID = outline.first { $0["name"] as? String == "greet" }?["id"] as? String
            #expect(named.compactMap { $0["id"] as? String } == [try #require(outlineID)])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func eachSymbolOfAFileHasItsOwnID() async throws {
        try await Self.withGraph { graph, _ in
            let outline = try await Self.outline(of: Self.fixtureFile, selecting: "id", on: graph)

            #expect(Set(outline.compactMap { $0["id"] as? String }).count == outline.count)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsFile() async throws {
        try await Self.withGraph { graph, _ in
            let items = try await Self.symbolItems(of: "symbol(name: \"helper\") { items { file { path } } }", on: graph)

            #expect(items.compactMap { ($0["file"] as? [String: Any])?["path"] as? String } == [Self.fixtureFile])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsSource() async throws {
        try await Self.withGraph { graph, _ in
            let items = try await Self.symbolItems(of: "symbol(name: \"helper\") { items { source } }", on: graph)

            let source = try #require(items.first?["source"] as? String)
            #expect(source.hasPrefix("func helper() -> String {"))
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolOfTheOutlineHasItsSource() async throws {
        try await Self.withGraph { graph, _ in
            let file = try await Self.file(
                of: "file(path: \"\(Self.fixtureFile)\") { symbols { name source } }", on: graph)

            let symbols = try #require(file["symbols"] as? [[String: Any]])
            let helper = try #require(symbols.first { $0["name"] as? String == "helper" })
            #expect((helper["source"] as? String)?.hasPrefix("func helper() -> String {") == true)
        }
    }

    // MARK: - Pages

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aPageOfOneSymbolHasANextCursor() async throws {
        try await Self.withGraph { graph, _ in
            let page = try await Self.symbolPage(name: Self.threeSymbolQuery, first: 1, after: nil, on: graph)

            #expect(page.nextCursor != nil)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func thePagesOfOneSymbolGiveEachSymbolOfTheWholeList() async throws {
        try await Self.withGraph { graph, _ in
            let whole = try await Self.symbolPage(name: Self.threeSymbolQuery, first: nil, after: nil, on: graph)
            var pagedIDs: [String] = []
            var cursor: String?
            repeat {
                let page = try await Self.symbolPage(name: Self.threeSymbolQuery, first: 1, after: cursor, on: graph)
                pagedIDs += page.ids
                cursor = page.nextCursor
            } while cursor != nil && pagedIDs.count <= Self.threeSymbolCount

            #expect(pagedIDs == whole.ids)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theDefaultPageHoldsEachOfThreeSymbolsAndNoNextCursor() async throws {
        try await Self.withGraph { graph, _ in
            let page = try await Self.symbolPage(name: Self.threeSymbolQuery, first: nil, after: nil, on: graph)

            #expect(page.ids.count == Self.threeSymbolCount && page.nextCursor == nil)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aPageSizeOfZeroGivesInvalidPageSize() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run("{ symbol(name: \"helper\", first: 0) { nextCursor } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_PAGE_SIZE"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aTextThatIsNotACursorGivesInvalidCursor() async throws {
        try await Self.withGraph { graph, _ in
            let response = try await Self.run(
                "{ symbol(name: \"helper\", after: \"not a cursor\") { nextCursor } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCursorOfTheSymbolsOfOneNameGivesInvalidCursorForAnotherName() async throws {
        try await Self.withGraph { graph, _ in
            let page = try await Self.symbolPage(name: Self.threeSymbolQuery, first: 1, after: nil, on: graph)
            let cursor = try #require(page.nextCursor)

            let response = try await Self.run(
                "{ symbol(name: \"\(Self.otherThreeSymbolQuery)\", after: \"\(cursor)\") { nextCursor } }", on: graph)

            #expect(try Self.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    // MARK: - Location

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDefinitionHasItsFile() async throws {
        try await Self.withGraph { graph, _ in
            let locations = try await Self.definitionOfTheCall(selecting: "file { path }", on: graph)

            #expect(locations.compactMap { ($0["file"] as? [String: Any])?["path"] as? String } == [Self.fixtureFile])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDefinitionHasTheSymbolThatHoldsItsLine() async throws {
        try await Self.withGraph { graph, _ in
            let locations = try await Self.definitionOfTheCall(selecting: "symbol { qualifiedName }", on: graph)

            #expect(locations.compactMap { ($0["symbol"] as? [String: Any])?["qualifiedName"] as? String } == ["helper"])
        }
    }

    @Test
    func theNarrowestSymbolThatHoldsALineIsTheInnerSymbol() {
        let symbol = CodeContextGraphResolver.narrowestSymbol(
            in: Self.outlineLocations, holding: ToolCoordinates.zeroBased(line: Self.callLine))

        #expect(symbol?.qualifiedPath == "Greeter.greet")
    }

    @Test
    func aLineThatNoSymbolHoldsHasNoSymbol() {
        let blankLine = ToolCoordinates.zeroBased(line: Self.helperLine - 1)

        #expect(CodeContextGraphResolver.narrowestSymbol(in: Self.outlineLocations, holding: blankLine) == nil)
    }

    // MARK: - Helpers

    /// The outline of the fixture, with 0-based lines.
    private static let outlineLocations = [
        outlineLocation(name: "Greeter", qualifiedPath: "Greeter", kind: .type, lines: greeterLines),
        outlineLocation(name: "greet", qualifiedPath: "Greeter.greet", kind: .method, lines: greetLines),
        outlineLocation(name: "helper", qualifiedPath: "helper", kind: .function, lines: helperLines),
    ]

    /// Makes one symbol of the outline of the fixture.
    ///
    /// - Parameters:
    ///   - name: The short name.
    ///   - qualifiedPath: The qualified name.
    ///   - kind: The kind.
    ///   - lines: The 0-based first and last line.
    /// - Returns: The symbol, from tree-sitter.
    private static func outlineLocation(
        name: String, qualifiedPath: String, kind: SymbolMetaType, lines: ClosedRange<Int>
    ) -> SymbolLocation {
        SymbolLocation(
            name: name, qualifiedPath: qualifiedPath, kind: kind, filePath: fixtureFile, startLine: lines.lowerBound,
            startColumn: 0, endLine: lines.upperBound, endColumn: 0, detail: nil, source: .treeSitter)
    }

    /// One page of `symbol(name:first:after:)`: the ids of its items and its
    /// next cursor.
    private struct SymbolPage {
        /// The id of each item.
        let ids: [String]

        /// The cursor of the next page, or `nil` on the last page.
        let nextCursor: String?
    }

    /// Runs `symbol(name:first:after:)` and reads its page.
    ///
    /// - Parameters:
    ///   - name: The name.
    ///   - first: The size of the page, or `nil` for the default.
    ///   - after: The cursor, or `nil` for the first page.
    ///   - graph: The endpoint.
    /// - Returns: The page.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func symbolPage(
        name: String, first: Int?, after: String?, on graph: CodeContextGraph
    ) async throws -> SymbolPage {
        let firstArgument = first.map { ", first: \($0)" } ?? ""
        let afterArgument = after.map { ", after: \"\($0)\"" } ?? ""
        let data = try await data(
            of: "{ symbol(name: \"\(name)\"\(firstArgument)\(afterArgument)) { items { id } nextCursor } }", on: graph)
        let page = try #require(data["symbol"] as? [String: Any])
        let items = try #require(page["items"] as? [[String: Any]])
        return SymbolPage(ids: items.compactMap { $0["id"] as? String }, nextCursor: page["nextCursor"] as? String)
    }

    /// Runs one root field of `symbol(name:...)` and reads the items of its page.
    ///
    /// - Parameters:
    ///   - field: The field with its selection, for example
    ///     `symbol(name: "helper") { items { name } }`.
    ///   - graph: The endpoint.
    /// - Returns: The items.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func symbolItems(of field: String, on graph: CodeContextGraph) async throws -> [[String: Any]] {
        let page = try #require(try await data(of: "{ \(field) }", on: graph)["symbol"] as? [String: Any])
        return try #require(page["items"] as? [[String: Any]])
    }

    /// Runs one `file(path:)` field and reads its object.
    ///
    /// - Parameters:
    ///   - field: The field with its selection.
    ///   - graph: The endpoint.
    /// - Returns: The `CodeFile` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require` for a null file.
    private static func file(of field: String, on graph: CodeContextGraph) async throws -> [String: Any] {
        try #require(try await data(of: "{ \(field) }", on: graph)["file"] as? [String: Any])
    }

    /// Runs `symbols(path:)` and reads the outline of a file.
    ///
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - selection: The selection of each symbol, for example `name id`.
    ///   - graph: The endpoint.
    /// - Returns: The symbols of the outline.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func outline(
        of path: String, selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [[String: Any]] {
        let query = "{ symbols(path: \"\(path)\") { \(selection) } }"
        return try #require(try await data(of: query, on: graph)["symbols"] as? [[String: Any]])
    }

    /// Runs `definition` at the call of `helper()` and reads its locations.
    ///
    /// - Parameters:
    ///   - selection: The selection of each `Location`.
    ///   - graph: The endpoint.
    /// - Returns: The locations.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func definitionOfTheCall(
        selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [[String: Any]] {
        let query =
            "{ definition(path: \"\(fixtureFile)\", line: \(callLine), column: \(callColumn)) { \(selection) } }"
        return try #require(try await data(of: query, on: graph)["definition"] as? [[String: Any]])
    }
}
