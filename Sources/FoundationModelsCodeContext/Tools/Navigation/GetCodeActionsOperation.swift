import FoundationModels
import Operations

/// The `get code_actions` operation, a field of the group `code`.
///
/// It finds the code actions of a range in a file, for example a quick fix or
/// a refactor.
///
/// The operation does not take diagnostics, because a `Diagnostic` is not a
/// supported parameter type. It gives an empty list of diagnostics to the
/// engine.
@Operation(
    verb: "get",
    noun: "code_actions",
    description: "Find the code actions of a range in a file, for example a quick fix or a refactor.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetCodeActionsOperation {
    /// The file that holds the range.
    @Guide(description: ParameterGuide.navigationFile)
    @OperationParam(aliases: ["path", "filePath", "filename"])
    var file: String

    /// The line where the range starts.
    @Guide(description: "The line where the range starts in the file. The first line is line 1.")
    @OperationParam(aliases: ["line", "fromLine", "startRow"])
    var startLine: Int

    /// The column where the range starts in its line.
    @Guide(
        description:
            "The column where the range starts in its line, in UTF-16 units. The first column is column 1; 0 also means the start of the line."
    )
    @OperationParam(aliases: ["column", "startColumn", "fromColumn"])
    var startCharacter: Int

    /// The line where the range ends.
    @Guide(description: "The line where the range ends in the file. The first line is line 1.")
    @OperationParam(aliases: ["toLine", "endRow"])
    var endLine: Int

    /// The column where the range ends in its line.
    @Guide(
        description:
            "The column where the range ends in its line, in UTF-16 units. The first column is column 1; 0 also means the start of the line."
    )
    @OperationParam(aliases: ["endColumn", "toColumn"])
    var endCharacter: Int

    /// The kinds of code action to keep, or `nil` for all the kinds.
    @Guide(
        description:
            "The kinds of code action to keep, for example quickfix or refactor. If you give no kind, the operation gives all the kinds."
    )
    @OperationParam(aliases: ["kinds", "actionKinds"])
    var only: [String]?
}

extension GetCodeActionsOperation {
    /// Calls `codeActions(filePath:startLine:startCharacter:endLine:endCharacter:diagnostics:only:)`.
    ///
    /// The call gives an empty list of diagnostics, because the operation has
    /// no diagnostics parameter: a `Diagnostic` is not a supported parameter
    /// type. The model gives the range from 1; `ToolCoordinates` converts it
    /// to the 0-based range of the engine.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<CodeActionsResult> {
        try await ToolSupport.outcome {
            try await context.operating.codeActions(
                filePath: try context.sessionPath(of: file),
                startLine: ToolCoordinates.zeroBased(line: startLine),
                startCharacter: ToolCoordinates.zeroBased(character: startCharacter) ?? 0,
                endLine: ToolCoordinates.zeroBased(line: endLine),
                endCharacter: ToolCoordinates.zeroBased(character: endCharacter) ?? 0,
                diagnostics: [],
                only: only
            )
        }
    }
}

extension GetCodeActionsOperation: Generable {
    /// The schema of the operation, from its parameter metadata.
    static var generationSchema: GenerationSchema {
        ToolListParameter.schema(of: Self.self)
    }

    /// The payload that decodes to this operation.
    var generatedContent: GeneratedContent {
        ToolListParameter.content(of: [
            ("file", file), ("startLine", startLine), ("startCharacter", startCharacter),
            ("endLine", endLine), ("endCharacter", endCharacter), ("only", only),
        ])
    }

    /// Decodes the operation. `only` is a text or a list of texts, as a
    /// GraphQL list argument takes one value, so each tool that hosts the
    /// operation takes a bare text.
    ///
    /// - Parameter content: The payload of the call.
    /// - Throws: An error when a parameter has a value of the wrong type.
    init(_ content: GeneratedContent) throws {
        self.init(
            file: try content.value(String.self, forProperty: "file"),
            startLine: try content.value(Int.self, forProperty: "startLine"),
            startCharacter: try content.value(Int.self, forProperty: "startCharacter"),
            endLine: try content.value(Int.self, forProperty: "endLine"),
            endCharacter: try content.value(Int.self, forProperty: "endCharacter"),
            only: try ToolListParameter.strings(in: content, forProperty: "only"))
    }
}
