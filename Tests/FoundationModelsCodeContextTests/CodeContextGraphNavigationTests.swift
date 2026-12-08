import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the navigation edges of the code graph of the `codeContext`
/// endpoint: `position(path:line:column:)` and the `Position` node, and the
/// edges `hover`, `definition`, `typeDefinition`, `references`,
/// `implementations`, `callers` and `callees` of `Symbol`.
///
/// The fixture has no project marker, thus no LSP daemon starts and the index
/// layers answer each query. `Greeter.greet()` calls `helper()`, `welcome()`
/// calls `Greeter.greet()`, `ping(_:)` and `pong(_:)` call each other, and
/// `pingTwice()` calls `ping(_:)` two times.
/// The tree-sitter layer writes no edge for a call of a function to itself,
/// thus the walk over a recursive function is tested on a call graph that
/// holds that edge.
struct CodeContextGraphNavigationTests {
    // MARK: - Constants

    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Navigation.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// The fixture: a chain of calls and a mutually recursive pair.
    private static let fixtureSource = """
        struct Greeter {
            func greet() -> String {
                return helper()
            }
        }

        func helper() -> String {
            "hello"
        }

        func welcome() -> String {
            Greeter().greet()
        }

        func ping(_ value: Int) -> Int {
            value <= 0 ? 0 : pong(value - 1)
        }

        func pong(_ value: Int) -> Int {
            value <= 0 ? 0 : ping(value - 1)
        }

        func pingTwice() -> Int {
            ping(1) + ping(2)
        }
        """

    /// The line of the call `helper()` in `greet()`.
    private static let callLine = 3

    /// The column of the first letter of the call `helper()` on ``callLine``.
    private static let callColumn = 16

    /// The line of the declaration of the free function `helper`.
    private static let helperLine = 7

    /// A column inside the name `helper` on ``helperLine``.
    private static let helperColumn = 6

    /// The line of the declaration of `ping(_:)`.
    private static let pingLine = 15

    /// A column inside the name `ping` on ``pingLine``, after its first
    /// letter: not the column of the name that the `Symbol` edges use.
    private static let pingInnerColumn = 7

    /// The depth that reaches each hop of the cycles of the fixture.
    private static let deepWalk = 5

    // MARK: - Position

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionFindsTheColumnOfTheNameOnTheLineWhenTheColumnIsLeftOut() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.position(
                "position(path: \"\(Self.fixtureFile)\", line: \(Self.callLine)) { column }", on: graph)

            #expect(position["column"] as? Int == Self.callColumn)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheSymbolThatHoldsTheLine() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfTheCall(selecting: "symbol { qualifiedName }", on: graph)

            #expect((position["symbol"] as? [String: Any])?["qualifiedName"] as? String == "Greeter.greet")
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheHoverText() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfHelper(selecting: "hover { text }", on: graph)

            #expect(((position["hover"] as? [String: Any])?["text"] as? String)?.contains("helper") == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheDefinitionOfTheCall() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfTheCall(selecting: "definition { line }", on: graph)

            #expect(Self.lines(of: position["definition"]) == [Self.helperLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheTypeDefinitionOfTheCall() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfTheCall(selecting: "typeDefinition { line }", on: graph)

            #expect(Self.lines(of: position["typeDefinition"]) == [Self.helperLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheReferencesOfTheDeclarationWithTheSymbolThatHoldsEach() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfHelper(
                selecting: "references { items { line symbol { qualifiedName } } }", on: graph)

            let items = Self.items(of: position["references"])
            #expect(items.contains { item in Self.qualifiedName(of: item["symbol"]) == "Greeter.greet" })
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheImplementationsOfTheDeclaration() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfHelper(selecting: "implementations { items { line } }", on: graph)

            #expect(Self.items(of: position["implementations"]).compactMap { $0["line"] as? Int } == [Self.helperLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesTheCallersOfTheDeclaration() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfHelper(
                selecting: "callers { depth symbol { qualifiedName } }", on: graph)

            #expect(Self.edges(of: position["callers"]) == ["Greeter.greet@1"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCallerOfAPositionHasTheLineOfTheCall() async throws {
        try await Self.withGraph { graph in
            let position = try await Self.positionOfHelper(selecting: "callers { location { line } }", on: graph)

            let edges = try #require(position["callers"] as? [[String: Any]])
            #expect(edges.compactMap { ($0["location"] as? [String: Any])?["line"] as? Int } == [Self.callLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func positionGivesNullForAFileThatTheIndexDoesNotKnow() async throws {
        try await Self.withGraph { graph in
            let data = try await CodeContextGraphTests.data(
                of: "{ position(path: \"Missing.swift\", line: 1) { line } }", on: graph)

            #expect(data["position"] is NSNull)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aPositionColumnOfZeroGivesInvalidPosition() async throws {
        try await Self.withGraph { graph in
            let response = try await CodeContextGraphTests.run(
                "{ position(path: \"\(Self.fixtureFile)\", line: 1, column: 0) { line } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_POSITION"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aPositionPathOutsideTheFolderGivesInvalidPath() async throws {
        try await Self.withGraph { graph in
            let response = try await CodeContextGraphTests.run(
                "{ position(path: \"../\(Self.fixtureFile)\", line: 1) { line } }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_PATH"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReferencesPageSizeOfZeroGivesInvalidPageSize() async throws {
        try await Self.withGraph { graph in
            let response = try await CodeContextGraphTests.run(
                "{ position(path: \"\(Self.fixtureFile)\", line: \(Self.helperLine)) "
                    + "{ references(first: 0) { nextCursor } } }",
                on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_PAGE_SIZE"])
        }
    }

    // MARK: - Symbol edges

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsHoverText() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(named: "helper", selecting: "hover { text }", on: graph)

            #expect(((symbol["hover"] as? [String: Any])?["text"] as? String)?.contains("helper") == true)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsDefinition() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(named: "helper", selecting: "definition { line }", on: graph)

            #expect(Self.lines(of: symbol["definition"]) == [Self.helperLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsTypeDefinition() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(named: "helper", selecting: "typeDefinition { line }", on: graph)

            #expect(Self.lines(of: symbol["typeDefinition"]) == [Self.helperLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsReferences() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(
                named: "helper", selecting: "references { items { symbol { qualifiedName } } }", on: graph)

            let items = Self.items(of: symbol["references"])
            #expect(items.contains { item in Self.qualifiedName(of: item["symbol"]) == "Greeter.greet" })
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsImplementations() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(named: "helper", selecting: "implementations { items { line } }", on: graph)

            #expect(Self.items(of: symbol["implementations"]).compactMap { $0["line"] as? Int } == [Self.helperLine])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsCallers() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(
                named: "helper", selecting: "callers { depth symbol { qualifiedName } }", on: graph)

            #expect(Self.edges(of: symbol["callers"]) == ["Greeter.greet@1"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolHasItsCallees() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(
                named: "Greeter.greet", selecting: "callees { depth symbol { qualifiedName } }", on: graph)

            #expect(Self.edges(of: symbol["callees"]) == ["helper@1"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func callersOfDepthTwoGiveTheCallerOfTheCaller() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(
                named: "helper", selecting: "callers(depth: 2) { depth symbol { qualifiedName } }", on: graph)

            #expect(Self.edges(of: symbol["callers"]) == ["Greeter.greet@1", "welcome@2"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func nestedCallersGiveTheCallerOfTheCaller() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(
                named: "helper", selecting: "callers { symbol { callers { symbol { qualifiedName } } } }", on: graph)

            let callers = try #require(symbol["callers"] as? [[String: Any]])
            let nested = callers.flatMap { edge in
                ((edge["symbol"] as? [String: Any])?["callers"] as? [[String: Any]]) ?? []
            }
            #expect(nested.compactMap { Self.qualifiedName(of: $0["symbol"]) } == ["welcome"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aMutuallyRecursivePairGivesEachSymbolOneTimeAtItsFirstHop() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(
                named: "ping", selecting: "callees(depth: \(Self.deepWalk)) { depth symbol { qualifiedName } }",
                on: graph)

            #expect(Self.edges(of: symbol["callees"]) == ["pong@1", "ping@2"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCallEdgeHasTheFileOfTheCall() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(named: "helper", selecting: "callers { file { path } }", on: graph)

            let edges = try #require(symbol["callers"] as? [[String: Any]])
            #expect(edges.compactMap { ($0["file"] as? [String: Any])?["path"] as? String } == [Self.fixtureFile])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aSymbolThatNothingCallsHasNoCallers() async throws {
        try await Self.withGraph { graph in
            let symbol = try await Self.symbol(named: "welcome", selecting: "callers { depth }", on: graph)

            #expect(try #require(symbol["callers"] as? [[String: Any]]).isEmpty)
        }
    }

    // MARK: - The list of a cursor

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReferencesCursorGivesTheNextPageOfItsList() async throws {
        try await Self.withGraph { graph in
            let cursor = try await Self.firstReferencesCursorOfPing(on: graph)

            let next = try await Self.symbol(
                named: "ping", selecting: "references(first: 1, after: \"\(cursor)\") { items { line } }", on: graph)

            #expect(Self.items(of: next["references"]).count == 1)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReferencesCursorGivesInvalidCursorWithAnotherIncludeDeclaration() async throws {
        try await Self.withGraph { graph in
            let cursor = try await Self.firstReferencesCursorOfPing(on: graph)

            let response = try await Self.runOnPing(
                "references(includeDeclaration: true, after: \"\(cursor)\") { nextCursor }", on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReferencesCursorOfASymbolGivesInvalidCursorAtAnotherPosition() async throws {
        try await Self.withGraph { graph in
            let cursor = try await Self.firstReferencesCursorOfPing(on: graph)

            let response = try await CodeContextGraphTests.run(
                "{ position(path: \"\(Self.fixtureFile)\", line: \(Self.pingLine), column: \(Self.pingInnerColumn)) "
                    + "{ references(after: \"\(cursor)\") { nextCursor } } }",
                on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_CURSOR"])
        }
    }

    // MARK: - Call edges of a call graph

    @Test
    func theCallEdgesOfAWalkGiveEachSymbolAtItsFirstHop() {
        let first = Self.node(1, "first")
        let second = Self.node(2, "second")
        let graph = CallGraph(
            root: first, nodes: [first, second],
            edges: [
                CallGraphEdge(caller: first, callee: second, source: .treeSitter, depth: 1, callSites: []),
                CallGraphEdge(caller: second, callee: first, source: .treeSitter, depth: 2, callSites: []),
                CallGraphEdge(caller: first, callee: second, source: .treeSitter, depth: 3, callSites: []),
            ])

        let reached = CodeContextGraphResolver.firstHops(of: graph, walking: .callees)

        #expect(reached.map { "\($0.node.name)@\($0.depth)" } == ["second@1", "first@2"])
    }

    @Test
    func aRecursiveFunctionIsItsOwnCallerOneTime() {
        let countdown = Self.node(1, "countdown")
        let graph = CallGraph(
            root: countdown, nodes: [countdown],
            edges: [
                CallGraphEdge(caller: countdown, callee: countdown, source: .lsp, depth: 1, callSites: []),
                CallGraphEdge(caller: countdown, callee: countdown, source: .lsp, depth: 2, callSites: []),
            ])

        let reached = CodeContextGraphResolver.firstHops(of: graph, walking: .callers)

        #expect(reached.map { "\($0.node.name)@\($0.depth)" } == ["countdown@1"])
    }

    // MARK: - Helpers

    /// Makes one node of a call graph.
    ///
    /// - Parameters:
    ///   - id: The id of the symbol.
    ///   - name: The name of the symbol.
    /// - Returns: The node, in the fixture file at line 0.
    private static func node(_ id: Int64, _ name: String) -> CallGraphNode {
        CallGraphNode(symbolID: id, name: name, filePath: fixtureFile, startLine: 0)
    }

    /// Gives the endpoint over this file's fixture to `body`, through
    /// `CodeContextGraphTests.withGraph(source:file:embeddingDimension:_:)`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    private static func withGraph(_ body: (CodeContextGraph) async throws -> Void) async throws {
        try await CodeContextGraphTests.withGraph(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension
        ) { graph, _ in
            try await body(graph)
        }
    }

    /// Runs one `position(...)` field and reads its object.
    ///
    /// - Parameters:
    ///   - field: The field with its selection.
    ///   - graph: The endpoint.
    /// - Returns: The `Position` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require` for a
    ///   null position.
    private static func position(_ field: String, on graph: CodeContextGraph) async throws -> [String: Any] {
        try #require(try await CodeContextGraphTests.data(of: "{ \(field) }", on: graph)["position"] as? [String: Any])
    }

    /// Runs `position` at the call of `helper()` in `greet()`.
    ///
    /// - Parameters:
    ///   - selection: The selection of the `Position`.
    ///   - graph: The endpoint.
    /// - Returns: The `Position` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func positionOfTheCall(
        selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [String: Any] {
        try await position(
            "position(path: \"\(fixtureFile)\", line: \(callLine), column: \(callColumn)) { \(selection) }", on: graph)
    }

    /// Runs `position` at the declaration of `helper`.
    ///
    /// - Parameters:
    ///   - selection: The selection of the `Position`.
    ///   - graph: The endpoint.
    /// - Returns: The `Position` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func positionOfHelper(
        selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [String: Any] {
        try await position(
            "position(path: \"\(fixtureFile)\", line: \(helperLine), column: \(helperColumn)) { \(selection) }",
            on: graph)
    }

    /// Runs `symbol(name:)` and reads its one match.
    ///
    /// - Parameters:
    ///   - name: The name or the qualified name of the symbol.
    ///   - selection: The selection of the `Symbol`.
    ///   - graph: The endpoint.
    /// - Returns: The `Symbol` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require` when the
    ///   name does not match exactly one symbol.
    private static func symbol(
        named name: String, selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [String: Any] {
        let data = try await CodeContextGraphTests.data(
            of: "{ symbol(name: \"\(name)\") { items { \(selection) } } }", on: graph)
        let items = items(of: data["symbol"])
        try #require(items.count == 1)
        return try #require(items.first)
    }

    /// Runs one field on the `Symbol` of `ping`.
    ///
    /// - Parameters:
    ///   - field: The field of the `Symbol`, with its selection.
    ///   - graph: The endpoint.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint.
    private static func runOnPing(_ field: String, on graph: CodeContextGraph) async throws -> String {
        try await CodeContextGraphTests.run("{ symbol(name: \"ping\") { items { \(field) } } }", on: graph)
    }

    /// Reads the cursor of the first page, of one item, of the references of
    /// the `Symbol` of `ping`, which has more than one reference.
    ///
    /// - Parameter graph: The endpoint.
    /// - Returns: The cursor of the next page.
    /// - Throws: A fault of the endpoint, or a failure of `#require` when the
    ///   page has no next cursor.
    private static func firstReferencesCursorOfPing(on graph: CodeContextGraph) async throws -> String {
        let symbol = try await symbol(named: "ping", selecting: "references(first: 1) { nextCursor }", on: graph)
        return try #require((symbol["references"] as? [String: Any])?["nextCursor"] as? String)
    }

    /// Reads the items of a page.
    ///
    /// - Parameter page: The page object of a response.
    /// - Returns: The items, or no item when `page` is not a page.
    private static func items(of page: Any?) -> [[String: Any]] {
        (page as? [String: Any])?["items"] as? [[String: Any]] ?? []
    }

    /// Reads the line of each location of a list.
    ///
    /// - Parameter locations: The list of locations of a response.
    /// - Returns: The lines, in order.
    private static func lines(of locations: Any?) -> [Int] {
        (locations as? [[String: Any]] ?? []).compactMap { $0["line"] as? Int }
    }

    /// Reads the qualified name of a symbol of a response.
    ///
    /// - Parameter symbol: The symbol object.
    /// - Returns: The qualified name, or `nil` when `symbol` is not a symbol.
    private static func qualifiedName(of symbol: Any?) -> String? {
        (symbol as? [String: Any])?["qualifiedName"] as? String
    }

    /// Reads each call edge of a list as `<qualifiedName>@<depth>`.
    ///
    /// - Parameter edges: The list of call edges of a response.
    /// - Returns: The edges, in order.
    private static func edges(of edges: Any?) -> [String] {
        (edges as? [[String: Any]] ?? []).map { edge in
            "\(qualifiedName(of: edge["symbol"]) ?? "")@\(edge["depth"] as? Int ?? 0)"
        }
    }
}
