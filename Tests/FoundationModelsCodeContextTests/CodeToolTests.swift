import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the `code` noun tool: its three operations, their model form, the
/// lookup of a descriptor, and the standard pages of each operation.
///
/// Each test indexes a small Swift fixture and calls the tool as the model
/// calls it: with a `GeneratedContent` payload. The fixture has no project
/// marker, so no LSP daemon starts, and the tree-sitter layer gives the
/// symbols.
struct CodeToolTests {
    /// The key of a refusal that a test compares with the shared `PageError`.
    enum RefusalField: String, Sendable {
        /// The shared error code.
        case code

        /// The correction that tells the model what to change.
        case correction

        /// Gives the value of this field for `error`.
        ///
        /// - Parameter error: The shared page error.
        /// - Returns: The code or the correction of `error`.
        func value(of error: PageError) -> String? {
            switch self {
            case .code: error.code
            case .correction: error.correction
            }
        }
    }

    /// One call with a bad page argument, and the shared refusal it must give.
    struct Refusal: Sendable, CustomTestStringConvertible {
        /// The payload of the call.
        let arguments: GeneratedContent

        /// The field of the refusal to compare.
        let field: RefusalField

        /// The shared page error whose field the refusal must give.
        let error: PageError

        /// The payload and the expected field, for the test report.
        var testDescription: String { "\(arguments.jsonString) gives the \(field.rawValue) of \(error)" }
    }

    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Greeter.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// A fixture with three symbols: `Greeter`, `Greeter.greet()` and the
    /// free function `helper()`.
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

    /// The declared op string of each operation, in the order of the tool.
    private static let declaredOperations = ["search code", "search symbols", "detect projects"]

    /// The model form of each operation in the tool `code`: the `op` choice
    /// and the snippet name, in the order of the tool.
    private static let modelForms = [
        ModelOperationName(op: "search", snippet: "search"),
        ModelOperationName(op: "search symbols", snippet: "searchSymbols"),
        ModelOperationName(op: "detect projects", snippet: "detectProjects"),
    ]

    /// Each list of names that the descriptor lookup takes, and the declared
    /// op string that each name of the list must find: the model forms, the
    /// declared names, the snippet names, and the singular `search symbol`.
    private static let descriptorLookups: [(names: [String], expected: [String])] = [
        (modelForms.map(\.op), declaredOperations),
        (declaredOperations, declaredOperations),
        (modelForms.map(\.snippet), declaredOperations),
        (["search symbol"], ["search symbols"]),
    ]

    /// The op strings that run `search symbols`: the declared name and the
    /// singular that the tool resolves to it.
    private static let searchSymbolsOps = ["search symbols", "search symbol"]

    /// The free text of the `search code` calls.
    private static let searchText = "hello"

    /// The query of the `search symbols` calls that find two symbols:
    /// `Greeter` and `Greeter.greet`.
    private static let twoSymbolQuery = "greet"

    /// The size of a page of one item.
    private static let onePage = 1

    /// A page size below one.
    private static let pageSizeBelowOne = 0

    /// The marker file that makes the workspace a Swift project.
    private static let swiftProjectMarker = "Package.swift"

    /// The text of the marker file.
    private static let swiftProjectMarkerSource = "// swift-tools-version: 6.2\n"

    /// A text that is not a cursor of any list.
    private static let notACursor = "not-a-cursor"

    /// The calls with a bad page argument whose refusal needs no earlier call.
    private static let refusals = [
        Refusal(
            arguments: GeneratedContent(properties: ["op": "detect projects", "cursor": notACursor]),
            field: .code,
            error: .invalidCursor
        ),
        Refusal(
            arguments: GeneratedContent(properties: ["op": "search", "query": searchText, "limit": pageSizeBelowOne]),
            field: .code,
            error: .pageSizeBelowOne
        ),
        Refusal(
            arguments: GeneratedContent(properties: ["op": "detect projects", "limit": pageSizeBelowOne]),
            field: .correction,
            error: .pageSizeBelowOne
        ),
    ]

    /// Indexes the fixture, makes the `code` tool, and gives the tool and the
    /// `CodeContext` to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withIndexedTool(
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await ToolTest.withIndexedTool(
            source: fixtureSource,
            file: fixtureFile,
            embeddingDimension: embeddingDimension,
            make: { try CodeTool.make(context: $0) },
            body
        )
    }

    /// Makes the workspace a Swift project, calls `detect projects`, and
    /// gives the page of the tool and the projects of the engine to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup, the call or `body` throws.
    private static func withDetectedProjectsPage(_ body: (NSDictionary, [DetectedProject]) throws -> Void) async throws {
        try await withIndexedTool { tool, context in
            try write(swiftProjectMarkerSource, to: swiftProjectMarker, in: context.rootDirectory)
            let projects = try await context.detectProjects()
            let page = try await object(of: tool, calling: GeneratedContent(properties: ["op": "detect projects"]))
            try body(page, projects)
        }
    }

    /// Calls the tool and parses its output as one JSON object.
    ///
    /// - Parameters:
    ///   - tool: The tool to call.
    ///   - arguments: The payload of the call.
    /// - Returns: The parsed output.
    /// - Throws: The error of the call, or an expectation failure when the
    ///   output is not a JSON object.
    private static func object(
        of tool: OperationTool<CodeContextToolContext>, calling arguments: GeneratedContent
    ) async throws -> NSDictionary {
        try TestJSON.parsedObject(fromText: try await tool.call(arguments: arguments))
    }

    /// Calls the tool with the bad page argument of `refusal`, and expects
    /// the field of the shared page error.
    ///
    /// - Parameters:
    ///   - tool: The tool to call.
    ///   - refusal: The call and the refusal that it must give.
    /// - Throws: The error of the call, or an expectation failure when the
    ///   output is not a JSON object.
    private static func expectRefusal(of tool: OperationTool<CodeContextToolContext>, _ refusal: Refusal) async throws {
        let answer = try await object(of: tool, calling: refusal.arguments)

        #expect(answer[refusal.field.rawValue] as? String == refusal.field.value(of: refusal.error))
    }

    // MARK: - The tool

    @Test
    func toolIsNamedCode() async throws {
        try await Self.withIndexedTool { tool, _ in
            #expect(tool.name == "code")
        }
    }

    @Test
    func toolDeclaresTheThreeOperations() async throws {
        try await Self.withIndexedTool { tool, _ in
            #expect(tool.operations.map(\.opString) == Self.declaredOperations)
        }
    }

    @Test
    func opChoicesAreTheModelFormsOfTheThreeOperations() async throws {
        try await Self.withIndexedTool { tool, _ in
            let schema = try TestJSON.encodedObject(tool.parameters)
            let op = try #require(schema.value(forKeyPath: "properties.op") as? NSDictionary)

            #expect(op["enum"] as? [String] == Self.modelForms.map(\.op))
        }
    }

    @Test
    func eachOperationIsInTheToolAndInGraphQL() async throws {
        try await Self.withIndexedTool { tool, _ in
            #expect(tool.operationDescriptors.map(\.exposure) == [.both, .both, .both])
        }
    }

    @Test
    func eachOperationStatesItsExposure() async throws {
        try await Self.withIndexedTool { tool, _ in
            #expect(tool.operationDescriptors.map(\.statesExposure) == [true, true, true])
        }
    }

    @Test
    func modelFormOfEachOperationIsAsStated() async throws {
        try await Self.withIndexedTool { tool, _ in
            #expect(ModelOperationName.of(descriptors: tool.modelOperationDescriptors, inTool: tool.name) == Self.modelForms)
        }
    }

    // MARK: - The descriptor lookup

    @Test(arguments: descriptorLookups)
    func descriptorLookupFindsTheOperationOfEachName(names: [String], expected: [String]) async throws {
        try await Self.withIndexedTool { tool, _ in
            let found = names.map { name in
                tool.operationDescriptor(for: GeneratedContent(properties: ["op": name]))?.opString
            }

            #expect(found == expected)
        }
    }

    // MARK: - Each operation runs

    @Test
    func searchCodeGivesAPageOfTheHits() async throws {
        try await Self.withIndexedTool { tool, context in
            let hits = try await context.searchCode(query: Self.searchText)

            try await ToolTest.expectEachPage(
                [(GeneratedContent(properties: ["op": "search", "query": Self.searchText]), try TestJSON.toolArray(hits.hits))],
                on: tool
            )
        }
    }

    @Test(arguments: searchSymbolsOps)
    func searchSymbolsGivesAPageOfTheMatches(op: String) async throws {
        try await Self.withIndexedTool { tool, context in
            let matches = try await context.searchSymbol(query: Self.twoSymbolQuery)

            try await ToolTest.expectEachPage(
                [(GeneratedContent(properties: ["op": op, "query": Self.twoSymbolQuery]), try TestJSON.toolArray(matches))],
                on: tool
            )
        }
    }

    @Test
    func detectProjectsGivesAPageOfTheProjects() async throws {
        try await Self.withDetectedProjectsPage { page, projects in
            let expected = try TestJSON.toolArray(projects)
            #expect(page["items"] as? NSArray == expected)
        }
    }

    @Test
    func detectProjectsCountsTheProjects() async throws {
        try await Self.withDetectedProjectsPage { page, projects in
            #expect(page["total"] as? Int == projects.count)
        }
    }

    // MARK: - The standard pages

    @Test
    func aPageOfOneGivesTheFirstItemAndACursor() async throws {
        try await Self.withIndexedTool { tool, context in
            let matches = try await context.searchSymbol(query: Self.twoSymbolQuery)
            let page = try await Self.object(
                of: tool,
                calling: GeneratedContent(properties: ["op": "search symbols", "query": Self.twoSymbolQuery, "limit": Self.onePage])
            )

            let expected = try TestJSON.toolArray(Array(matches.prefix(Self.onePage)))
            #expect(page["items"] as? NSArray == expected)
            #expect(page["nextCursor"] is String)
        }
    }

    @Test
    func theCursorGivesTheNextPage() async throws {
        try await Self.withIndexedTool { tool, context in
            let matches = try await context.searchSymbol(query: Self.twoSymbolQuery)
            let first = try await Self.object(
                of: tool,
                calling: GeneratedContent(properties: ["op": "search symbols", "query": Self.twoSymbolQuery, "first": Self.onePage])
            )
            let cursor = try #require(first["nextCursor"] as? String)

            try await ToolTest.expectEachPage(
                [
                    (
                        GeneratedContent(
                            properties: ["op": "search symbols", "query": Self.twoSymbolQuery, "limit": Self.onePage, "after": cursor]
                        ),
                        try TestJSON.toolArray(Array(matches.dropFirst().prefix(Self.onePage)))
                    )
                ],
                on: tool
            )
        }
    }

    @Test
    func aCursorOfAnotherQueryGivesTheSharedInvalidCursorCode() async throws {
        try await Self.withIndexedTool { tool, _ in
            let first = try await Self.object(
                of: tool,
                calling: GeneratedContent(properties: ["op": "search symbols", "query": Self.twoSymbolQuery, "limit": Self.onePage])
            )
            let cursor = try #require(first["nextCursor"] as? String)

            try await Self.expectRefusal(
                of: tool,
                Refusal(
                    arguments: GeneratedContent(properties: ["op": "search symbols", "query": "helper", "cursor": cursor]),
                    field: .code,
                    error: .invalidCursor
                )
            )
        }
    }

    @Test(arguments: refusals)
    func aBadPageArgumentGivesTheSharedRefusal(_ refusal: Refusal) async throws {
        try await Self.withIndexedTool { tool, _ in
            try await Self.expectRefusal(of: tool, refusal)
        }
    }
}
