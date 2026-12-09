import Foundation
import FoundationModels
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Runs each GraphQL document and each `code` tool call of the skill texts in
/// `Documentation/skills`, so a text cannot drift from the schema or from the
/// operations of the tools.
///
/// A document of a skill text has the group form of the unified GraphQL
/// namespace of a host: `{ code { … } }`. The group `code`
/// (`CodeContextGraph.catalogGroup`) delegates each of its fields to a root
/// field of the `codeContext` endpoint, so the test strips the group wrapper
/// and runs the inner selection against `codeContext` directly, with the root
/// field that the group maps each field to (``GroupDocument``).
///
/// A tool call of a skill text names an operation of the `code` noun tool.
/// That tool is a mount of a host, so the test runs each call through the
/// operation of this package's tools that does the same work.
struct SkillDocumentsTests {
    // MARK: - Constants

    /// The GraphQL documents of the skill texts.
    private static let documents = (try? SkillTexts.documents()) ?? []

    /// The `code` tool calls of the skill texts.
    private static let toolCalls = (try? SkillTexts.toolCalls()) ?? []

    /// The noun of the `code` tool, which drops from the model form of its
    /// own operations (Extras `ModelOperationName`).
    private static let codeToolNoun = "code"

    /// The operations of the `code` tool, from the table of the tool
    /// operations in TestudoApp `features/catalog-contract.md`, "How a tool
    /// is offered to a model".
    private static let codeToolOperations: [(verb: String, noun: String)] = [
        ("search", "code"), ("search", "symbols"), ("detect", "projects"),
    ]

    /// The file of the fixture that the skill texts walk.
    private static let greeterFile = "Sources/App/Greeter.swift"

    /// The test file of the fixture, which the skill texts find with grep.
    private static let greeterTestsFile = "Tests/AppTests/GreeterTests.swift"

    /// The file of the fixture with a copy of ``copiedFunction``.
    private static let bannerFile = "Sources/App/Banner.swift"

    /// A function that the fixture has two times, in ``greeterFile`` and in
    /// ``bannerFile``, longer than the smallest chunk that `duplicates`
    /// compares.
    private static let copiedFunction = """
        func shout(_ text: String) -> String {
            let words = text.split(separator: " ").map { word in word.uppercased() }
            return words.joined(separator: " ") + "!"
        }
        """

    /// The fixture at its commit: `Greeter.greet()` calls `helper()`,
    /// `welcome()` calls `Greeter.greet()`, and a copy of ``copiedFunction``
    /// ends the file.
    private static let greeterSource = """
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

        """ + copiedFunction

    /// The fixture in the working tree after the commit: `helper()` gives
    /// another text, so the working tree has a change.
    private static let changedGreeterSource = greeterSource.replacing("\"hello\"", with: "\"hi\"")

    /// The test of the fixture.
    private static let greeterTestsSource = """
        func testGreet() {
            let text = Greeter().greet()
            assert(text == "hello")
        }
        """

    /// The files of the fixture, as they are at the commit.
    private static let fixtureFiles = [
        GraphFixtureFile(path: greeterFile, source: greeterSource),
        GraphFixtureFile(path: greeterTestsFile, source: greeterTestsSource),
        GraphFixtureFile(path: bannerFile, source: copiedFunction),
    ]

    // MARK: - The texts

    /// The skill texts hold GraphQL documents and `code` tool calls.
    @Test
    func theSkillTextsHoldDocumentsAndToolCalls() throws {
        #expect(try [SkillTexts.documents().isEmpty, SkillTexts.toolCalls().isEmpty] == [false, false])
    }

    // MARK: - The documents

    /// Each document runs on the endpoint that the group `code` delegates to,
    /// with no error, and its data has the shape of its selection and a value.
    /// A model runs a document of a skill text, so each document runs in the
    /// context of a root model run: a mutation of a caller with no known
    /// origin gives `UNKNOWN_CALLER`.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: documents)
    func eachDocumentRunsWithTheShapeOfItsSelection(document: SkillDocument) async throws {
        try await Self.withFixture { graph, _ in
            let delegate = try GroupDocument(text: document.text, group: graph.catalogGroup)
            let text = try await ToolContext.$current.withValue(RunContexts.modelRun()) {
                try await CodeContextGraphTests.run(delegate.endpointText, on: graph)
            }
            let response = try CodeContextGraphTests.object(text)

            #expect(ResponseShape.problems(of: response, selecting: delegate.selectionSet) == [])
        }
    }

    // MARK: - The tool calls

    /// Each tool call names an operation of the `code` tool, in its model
    /// form.
    @Test(arguments: toolCalls)
    func eachToolCallNamesAnOperationOfTheCodeTool(call: SkillToolCall) {
        #expect(Self.operation(of: call) != nil)
    }

    /// Each tool call runs as the operation of this package's tools that does
    /// the same work, and gives a result, not a corrective message.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: toolCalls)
    func eachToolCallRunsOnTheToolsOfThePackage(call: SkillToolCall) async throws {
        let operation = try #require(Self.operation(of: call))
        try await Self.withFixture { _, context in
            let output = try await Self.perform(call, as: operation, on: context)

            #expect(!(try JSONSerialization.jsonObject(with: Data(output.utf8), options: .fragmentsAllowed) is String))
        }
    }

    // MARK: - Helpers

    /// Gives the declared op string of the `code` tool operation that a call
    /// names, in the model form of the operation (its `op` or its snippet
    /// name).
    ///
    /// - Parameter call: The call.
    /// - Returns: The op string, or `nil` when no operation of the tool has
    ///   that name.
    private static func operation(of call: SkillToolCall) -> String? {
        codeToolOperations.first { operation in
            let model = ModelOperationName.of(verb: operation.verb, noun: operation.noun, toolNoun: codeToolNoun)
            return [model.op, model.snippet].contains(call.name)
        }.map { operation in "\(operation.verb) \(operation.noun)" }
    }

    /// Runs one call through the tool of this package that has its operation.
    ///
    /// - Parameters:
    ///   - call: The call.
    ///   - operation: The declared op string of the call.
    ///   - context: The context of the tools.
    /// - Returns: The output of the tool.
    /// - Throws: An error of the tools, or a failure of `#require` when no
    ///   tool has the operation.
    private static func perform(
        _ call: SkillToolCall, as operation: String, on context: CodeContext<FakeLanguageServerConnection>
    ) async throws -> String {
        let arguments = try #require(
            try JSONSerialization.jsonObject(with: Data(call.arguments.utf8)) as? [String: Any])
        let payload = try JSONSerialization.data(withJSONObject: arguments.merging(["op": operation]) { _, op in op })
        let content = try GeneratedContent(json: String(decoding: payload, as: UTF8.self))
        let tools = try CodeContextTools.make(context: context).compactMap { tool in tool as? any OperationDescribing }
        let tool = try #require(tools.first { tool in tool.operationDescriptor(for: content) != nil })
        return try await tool.perform(content)
    }

    /// Commits the fixture in a new git repository, changes the working tree,
    /// indexes the files, and gives the endpoint and the context to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    private static func withFixture(
        _ body: (CodeContextGraph, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await CodeContextGraphTests.withGraph(files: fixtureFiles, committed: true) { graph, context, workspace in
            try write(changedGreeterSource, to: greeterFile, in: workspace.root)
            try await context.rebuildIndex(layer: .treeSitter)
            try await body(graph, context)
        }
    }
}
