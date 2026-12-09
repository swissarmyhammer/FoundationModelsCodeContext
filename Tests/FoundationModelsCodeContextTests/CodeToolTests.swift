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

    /// The free text of the `search code` calls.
    private static let searchText = "hello"

    /// The query of the `search symbols` calls that find two symbols:
    /// `Greeter` and `Greeter.greet`.
    private static let twoSymbolQuery = "greet"

    /// The size of a page of one item.
    private static let onePage = 1

    /// The marker file that makes the workspace a Swift project.
    private static let swiftProjectMarker = "Package.swift"

    /// The text of the marker file.
    private static let swiftProjectMarkerSource = "// swift-tools-version: 6.2\n"

    /// A text that is not a cursor of any list.
    private static let notACursor = "not-a-cursor"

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

    /// Calls the tool and parses its output as one JSON object.
    ///
    /// - Parameters:
    ///   - tool: The tool to call.
    ///   - properties: The payload of the call.
    /// - Returns: The parsed output.
    /// - Throws: The error of the call, or an expectation failure when the
    ///   output is not a JSON object.
    private static func object(
        of tool: OperationTool<CodeContextToolContext>, calling properties: KeyValuePairs<String, any ConvertibleToGeneratedContent>
    ) async throws -> NSDictionary {
        let output = try await tool.call(arguments: GeneratedContent(properties: properties))
        return try #require(try JSONSerialization.jsonObject(with: Data(output.utf8)) as? NSDictionary, "output: \(output)")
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

    @Test
    func descriptorLookupFindsEachOperationByItsModelForm() async throws {
        try await Self.withIndexedTool { tool, _ in
            let found = Self.modelForms.map { form in
                tool.operationDescriptor(for: GeneratedContent(properties: ["op": form.op]))?.opString
            }

            #expect(found == Self.declaredOperations)
        }
    }

    @Test
    func descriptorLookupFindsEachOperationByItsDeclaredName() async throws {
        try await Self.withIndexedTool { tool, _ in
            let found = Self.declaredOperations.map { op in
                tool.operationDescriptor(for: GeneratedContent(properties: ["op": op]))?.opString
            }

            #expect(found == Self.declaredOperations)
        }
    }

    @Test
    func descriptorLookupFindsEachOperationBySnippetName() async throws {
        try await Self.withIndexedTool { tool, _ in
            let found = Self.modelForms.map { form in
                tool.operationDescriptor(for: GeneratedContent(properties: ["op": form.snippet]))?.opString
            }

            #expect(found == Self.declaredOperations)
        }
    }

    @Test
    func singularSearchSymbolResolvesToSearchSymbols() async throws {
        try await Self.withIndexedTool { tool, _ in
            let descriptor = tool.operationDescriptor(for: GeneratedContent(properties: ["op": "search symbol"]))

            #expect(descriptor?.opString == "search symbols")
        }
    }

    // MARK: - Each operation runs

    @Test
    func searchCodeGivesAPageOfTheHits() async throws {
        try await Self.withIndexedTool { tool, context in
            let hits = try await context.searchCode(query: Self.searchText)
            let page = try await Self.object(of: tool, calling: ["op": "search", "query": Self.searchText])

            let expected = try TestJSON.toolArray(hits.hits)
            #expect(page["items"] as? NSArray == expected)
        }
    }

    @Test
    func searchSymbolsGivesAPageOfTheMatches() async throws {
        try await Self.withIndexedTool { tool, context in
            let matches = try await context.searchSymbol(query: Self.twoSymbolQuery)
            let page = try await Self.object(of: tool, calling: ["op": "search symbols", "query": Self.twoSymbolQuery])

            let expected = try TestJSON.toolArray(matches)
            #expect(page["items"] as? NSArray == expected)
        }
    }

    @Test
    func theSingularSearchSymbolRunsSearchSymbols() async throws {
        try await Self.withIndexedTool { tool, context in
            let matches = try await context.searchSymbol(query: Self.twoSymbolQuery)
            let page = try await Self.object(of: tool, calling: ["op": "search symbol", "query": Self.twoSymbolQuery])

            let expected = try TestJSON.toolArray(matches)
            #expect(page["items"] as? NSArray == expected)
        }
    }

    @Test
    func detectProjectsGivesAPageOfTheProjects() async throws {
        try await Self.withIndexedTool { tool, context in
            try write(Self.swiftProjectMarkerSource, to: Self.swiftProjectMarker, in: context.rootDirectory)
            let projects = try await context.detectProjects()
            let page = try await Self.object(of: tool, calling: ["op": "detect projects"])

            let expected = try TestJSON.toolArray(projects)
            #expect(page["items"] as? NSArray == expected)
        }
    }

    @Test
    func detectProjectsCountsTheProjects() async throws {
        try await Self.withIndexedTool { tool, context in
            try write(Self.swiftProjectMarkerSource, to: Self.swiftProjectMarker, in: context.rootDirectory)
            let projects = try await context.detectProjects()
            let page = try await Self.object(of: tool, calling: ["op": "detect projects"])

            #expect(page["total"] as? Int == projects.count)
        }
    }

    // MARK: - The standard pages

    @Test
    func aPageOfOneGivesTheFirstItemAndACursor() async throws {
        try await Self.withIndexedTool { tool, context in
            let matches = try await context.searchSymbol(query: Self.twoSymbolQuery)
            let page = try await Self.object(
                of: tool, calling: ["op": "search symbols", "query": Self.twoSymbolQuery, "limit": Self.onePage])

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
                of: tool, calling: ["op": "search symbols", "query": Self.twoSymbolQuery, "first": Self.onePage])
            let cursor = try #require(first["nextCursor"] as? String)
            let second = try await Self.object(
                of: tool,
                calling: ["op": "search symbols", "query": Self.twoSymbolQuery, "limit": Self.onePage, "after": cursor])

            let expected = try TestJSON.toolArray(Array(matches.dropFirst().prefix(Self.onePage)))
            #expect(second["items"] as? NSArray == expected)
        }
    }

    @Test
    func aCursorOfAnotherQueryGivesTheSharedInvalidCursorCode() async throws {
        try await Self.withIndexedTool { tool, _ in
            let first = try await Self.object(
                of: tool, calling: ["op": "search symbols", "query": Self.twoSymbolQuery, "limit": Self.onePage])
            let cursor = try #require(first["nextCursor"] as? String)
            let refusal = try await Self.object(
                of: tool, calling: ["op": "search symbols", "query": "helper", "cursor": cursor])

            #expect(refusal["code"] as? String == PageError.invalidCursor.code)
        }
    }

    @Test
    func aTextThatIsNotACursorGivesTheSharedInvalidCursorCode() async throws {
        try await Self.withIndexedTool { tool, _ in
            let refusal = try await Self.object(of: tool, calling: ["op": "detect projects", "cursor": Self.notACursor])

            #expect(refusal["code"] as? String == PageError.invalidCursor.code)
        }
    }

    @Test
    func aPageSizeBelowOneGivesTheSharedInvalidPageSizeCode() async throws {
        try await Self.withIndexedTool { tool, _ in
            let refusal = try await Self.object(of: tool, calling: ["op": "search", "query": Self.searchText, "limit": 0])

            #expect(refusal["code"] as? String == PageError.pageSizeBelowOne.code)
        }
    }

    @Test
    func theRefusalOfAPageGivesTheCorrectionOfTheSharedError() async throws {
        try await Self.withIndexedTool { tool, _ in
            let refusal = try await Self.object(of: tool, calling: ["op": "detect projects", "limit": 0])

            #expect(refusal["correction"] as? String == PageError.pageSizeBelowOne.correction)
        }
    }
}
