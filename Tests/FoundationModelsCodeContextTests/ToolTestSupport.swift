import Foundation
import FoundationModels
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// The shared helpers of the FoundationModels tool tests.
///
/// Each tool test indexes a small fixture, makes its tool, and calls the tool
/// as a host calls it, with `perform(_:)`: most operations are GraphQL only
/// (`exposure: .graphQL`), so a model call of them gets the corrective of the
/// group, and the host path runs each operation of the tool. These helpers
/// hold that shared work, so each suite gives only its own fixture and its
/// own tool factory.
enum ToolTest {
    /// One tool call, and the expectation that its output must meet.
    typealias ExpectedCall<Expected> = (arguments: GeneratedContent, expected: Expected)

    /// One tool call, and the JSON text that the call must give.
    typealias Call = ExpectedCall<String>

    /// One tool call that gives a corrective message, and the key words that
    /// the message must hold.
    ///
    /// The key words are the parameter names and the scope names that the
    /// message must tell the model. A test that compares the message with the
    /// production text cannot fail, and a full copy of the text is a second
    /// copy to keep in sync. The key words fail the test when the message is
    /// broken or when it names a different parameter or scope.
    typealias CorrectiveCall = ExpectedCall<[String]>

    /// One tool call that gives one page, and the items, as a parsed JSON
    /// array, that the page must hold.
    typealias PageCall = ExpectedCall<NSArray>

    /// The process identifier of the fake language-server connection.
    private static let fakeProcessIdentifier: Int32 = 1

    /// Indexes one fixture file in a new temporary workspace and gives the
    /// started `CodeContext` to `body`.
    ///
    /// `start()` returns before the first index pass is complete. Thus this
    /// helper calls `waitForFirstIndexPass()` after `start()`, and `body`
    /// receives a `CodeContext` whose first index pass is complete.
    ///
    /// The workspace has no project marker, so no LSP daemon starts, and the
    /// tree-sitter layer answers each operation. The `CodeContext` stops after
    /// `body`, also when `body` throws.
    ///
    /// - Parameters:
    ///   - source: The text of the fixture file.
    ///   - file: The path of the fixture file, relative to the workspace root.
    ///   - embeddingDimension: The dimension of the fake embedding vectors.
    ///   - selection: The selection factory of the `CodeContext`. Defaults to a model that selects
    ///     every candidate.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    static func withStartedContext(
        source: String,
        file: String,
        embeddingDimension: Int,
        selection: @escaping SelectionFactory = selectingEveryCandidateFactory(),
        _ body: (CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            try write(source, to: file, in: root)
            try await withStartedContext(
                rootDirectory: root, embeddingDimension: embeddingDimension, selection: selection, body
            )
        }
    }

    /// Starts a `CodeContext` on a workspace that the test prepared, and
    /// gives the `CodeContext` to `body` after its first index pass.
    ///
    /// Use this helper when a test must write more than one file, or must make
    /// a git repository, before the index pass. The workspace must have no
    /// project marker, so no LSP daemon starts. The `CodeContext` stops after
    /// `body`, also when `body` throws.
    ///
    /// - Parameters:
    ///   - root: The workspace root, with the files of the test in it.
    ///   - embeddingDimension: The dimension of the fake embedding vectors.
    ///   - selection: The selection factory of the `CodeContext`. Defaults to a model that selects
    ///     every candidate.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    static func withStartedContext(
        rootDirectory root: URL,
        embeddingDimension: Int,
        selection: @escaping SelectionFactory = selectingEveryCandidateFactory(),
        _ body: (CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        let context = try await CodeContext<FakeLanguageServerConnection>(
            rootDirectory: root,
            embedder: FakeEmbedder(vectorLength: embeddingDimension),
            selection: selection,
            eventSource: FakeFileEventSource(),
            autoInstall: LspAutoInstall(isEnabled: false),
            connectionFactory: fakeConnectionFactory(pid: fakeProcessIdentifier, processState: ProcessState())
        )
        try await context.start()
        await context.waitForFirstIndexPass()
        try await withAsyncCleanup {
            try await body(context)
        } cleanup: {
            await context.stop()
        }
    }

    /// Indexes one fixture file in a new temporary workspace, makes the tool,
    /// and gives the tool and the `CodeContext` to `body`.
    ///
    /// The setup is the setup of `withStartedContext(source:file:embeddingDimension:_:)`.
    ///
    /// - Parameters:
    ///   - source: The text of the fixture file.
    ///   - file: The path of the fixture file, relative to the workspace root.
    ///   - embeddingDimension: The dimension of the fake embedding vectors.
    ///   - selection: The selection factory of the `CodeContext`. Defaults to a model that selects
    ///     every candidate.
    ///   - make: Makes the tool from the tool context.
    ///   - body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    static func withIndexedTool(
        source: String,
        file: String,
        embeddingDimension: Int,
        selection: @escaping SelectionFactory = selectingEveryCandidateFactory(),
        make: (CodeContextToolContext) throws -> OperationTool<CodeContextToolContext>,
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withStartedContext(
            source: source, file: file, embeddingDimension: embeddingDimension, selection: selection
        ) { context in
            try await body(try make(CodeContextToolContext(operating: context)), context)
        }
    }

    /// A set of operations that a test fuses into one test tool.
    struct OperationSet: Sendable {
        /// The name of the test tool.
        let tool: String

        /// The operations of the set.
        let operations: [AnyOperation<CodeContextToolContext>]
    }

    /// The operation sets of the package: the search operations
    /// (`Tools/Search/`), the navigation operations (`Tools/Navigation/`) and
    /// the index operations (`Tools/Index/`). Only the `code` tool mounts
    /// operations in the package, and it holds three of them. A suite of the
    /// other operations calls them through a test tool of its set.
    static let operationSets = [
        OperationSet(
            tool: CodeTool.name,
            operations: [
                AnyOperation(GetSymbolOperation.self),
                AnyOperation(SearchSymbolsOperation.self),
                AnyOperation(ListSymbolOperation.self),
                AnyOperation(GetCallgraphOperation.self),
                AnyOperation(GetBlastradiusOperation.self),
                AnyOperation(GrepCodeOperation.self),
                AnyOperation(SearchCodeOperation.self),
                AnyOperation(FindDuplicatesOperation.self),
                AnyOperation(QueryAstOperation.self),
            ]),
        OperationSet(
            tool: CodeTool.name,
            operations: [
                AnyOperation(GetDefinitionOperation.self),
                AnyOperation(GetTypeDefinitionOperation.self),
                AnyOperation(GetHoverOperation.self),
                AnyOperation(GetReferencesOperation.self),
                AnyOperation(GetImplementationsOperation.self),
                AnyOperation(GetCodeActionsOperation.self),
                AnyOperation(GetRenameEditsOperation.self),
                AnyOperation(GetInboundCallsOperation.self),
                AnyOperation(SearchWorkspaceSymbolOperation.self),
                AnyOperation(GetDiagnosticsOperation.self),
            ]),
        OperationSet(
            tool: CodeTool.name,
            operations: [
                AnyOperation(GetStatusOperation.self),
                AnyOperation(GetLspStatusOperation.self),
                AnyOperation(StopLspOperation.self),
                AnyOperation(StartLspOperation.self),
                AnyOperation(RebuildIndexOperation.self),
                AnyOperation(DetectProjectsOperation.self),
            ]),
    ]

    /// Each operation of the package.
    static var allOperations: [AnyOperation<CodeContextToolContext>] {
        operationSets.flatMap(\.operations)
    }

    /// An operation of the set of the search operations, which names that set.
    static let searchOperationSet = GetSymbolOperation.opString

    /// An operation of the set of the navigation operations, which names that
    /// set.
    static let navigationOperationSet = GetHoverOperation.opString

    /// An operation of the set of the index operations, which names that set.
    static let indexOperationSet = GetStatusOperation.opString

    /// Gives a factory of a test tool that fuses the operations of one of the
    /// ``operationSets``, with no alias table.
    ///
    /// Only the `code` noun tool fuses operations in the package. A suite of
    /// the other operations calls them through this test tool, as a host
    /// calls a tool (`perform(_:)`), so each operation runs with the resolver
    /// and the encoder of a tool.
    ///
    /// - Parameter opString: The op string of an operation of the set, for
    ///   example ``navigationOperationSet``.
    /// - Returns: The factory, for `withIndexedTool(source:file:embeddingDimension:selection:make:_:)`.
    static func fusing(operationSet opString: String) -> (CodeContextToolContext) throws -> OperationTool<
        CodeContextToolContext
    > {
        { context in
            let operationSet = try #require(
                operationSets.first { set in
                    set.operations.contains { operation in operation.opString == opString }
                })
            return try OperationTool(
                name: operationSet.tool, description: "The operations of the set of \(opString).",
                context: context, operations: operationSet.operations)
        }
    }

    /// Calls `tool` with the arguments of each call, and expects the JSON text
    /// of that call.
    ///
    /// - Parameters:
    ///   - calls: The tool calls and their expected JSON text.
    ///   - tool: The tool to call.
    /// - Throws: The error that the tool throws.
    static func expectEachCall(_ calls: [Call], on tool: OperationTool<CodeContextToolContext>) async throws {
        try await checkEachOutput(of: calls, on: tool) { output, expected, arguments in
            #expect(output == expected, "arguments: \(arguments.jsonString)")
        }
    }

    /// Calls `tool` with the arguments of each call, and expects one page
    /// whose `items` are the items of that call.
    ///
    /// The items are the engine list, made with `TestJSON.toolArray(_:)`, so
    /// the check needs no copy of the page code.
    ///
    /// - Parameters:
    ///   - calls: The tool calls and the items of their pages.
    ///   - tool: The tool to call.
    /// - Throws: The error that the tool throws, a parse error when an output
    ///   is not JSON, or an expectation failure when an output is not a JSON
    ///   object.
    static func expectEachPage(_ calls: [PageCall], on tool: OperationTool<CodeContextToolContext>) async throws {
        try await checkEachOutput(of: calls, on: tool) { output, items, arguments in
            let page = try TestJSON.parsedObject(fromText: output)
            #expect(page["items"] as? NSArray == items, "arguments: \(arguments.jsonString), output: \(output)")
        }
    }

    /// Calls `tool` with the arguments of each call, and expects a corrective
    /// message that holds each key word of that call.
    ///
    /// A corrective message is one JSON string. This helper decodes it with
    /// `decodedString(_:)`, and then checks the key words with
    /// `expectKeyWords(_:in:context:sourceLocation:)`.
    ///
    /// - Parameters:
    ///   - calls: The tool calls and the key words of their corrective
    ///     messages.
    ///   - tool: The tool to call.
    ///   - sourceLocation: The location of the caller, for a failure.
    /// - Throws: The error that the tool throws, or a `DecodingError` when an
    ///   output is not one JSON string.
    static func expectEachCorrectiveMessage(
        _ calls: [CorrectiveCall],
        on tool: OperationTool<CodeContextToolContext>,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        try await checkEachOutput(of: calls, on: tool) { output, keyWords, arguments in
            expectKeyWords(
                keyWords,
                in: try decodedString(output),
                context: "arguments: \(arguments.jsonString)",
                sourceLocation: sourceLocation
            )
        }
    }

    /// Expects that `message` holds each key word.
    ///
    /// - Parameters:
    ///   - keyWords: The words that `message` must hold, for example
    ///     "parameter `file`" and "scope `file`".
    ///   - message: The corrective message to examine.
    ///   - context: More text for a failure, for example the tool arguments.
    ///   - sourceLocation: The location of the caller, for a failure.
    static func expectKeyWords(
        _ keyWords: [String],
        in message: String,
        context: String = "",
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        for keyWord in keyWords {
            #expect(
                message.contains(keyWord),
                "key word: \(keyWord), message: \(message) \(context)",
                sourceLocation: sourceLocation
            )
        }
    }

    /// Calls `tool` as a host calls it (`perform(_:)`) with the arguments of
    /// each call, and gives each raw output to `check` with the expectation
    /// of its call.
    ///
    /// - Parameters:
    ///   - calls: The tool calls and their expectations.
    ///   - tool: The tool to call.
    ///   - check: Examines one output. It receives the raw output, the
    ///     expectation and the arguments of the call.
    /// - Throws: The error that the tool or `check` throws.
    private static func checkEachOutput<Expected>(
        of calls: [ExpectedCall<Expected>],
        on tool: OperationTool<CodeContextToolContext>,
        _ check: (String, Expected, GeneratedContent) throws -> Void
    ) async throws {
        for call in calls {
            let output = try await tool.perform(call.arguments)
            try check(output, call.expected, call.arguments)
        }
    }

    /// Decodes a tool output that is one JSON string, for example a corrective
    /// message of an operation.
    ///
    /// - Parameter output: The tool output.
    /// - Returns: The decoded string.
    /// - Throws: A `DecodingError` when `output` is not one JSON string.
    static func decodedString(_ output: String) throws -> String {
        try JSONDecoder().decode(String.self, from: Data(output.utf8))
    }
}
