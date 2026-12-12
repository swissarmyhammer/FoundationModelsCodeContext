import FoundationModels
import Operations

/// The `get hover` operation, a field of the group `code`.
///
/// It gives the type, the signature or the documentation of the symbol at a
/// position.
@Generable
@Operation(
    verb: "get",
    noun: "hover",
    description: "Give the type, the signature or the documentation of the symbol at a position in a file.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetHoverOperation {
    /// The file that holds the position.
    @Guide(description: ParameterGuide.navigationFile)
    @OperationParam(aliases: ["path", "filePath", "filename"])
    var file: String

    /// The line of the position.
    @Guide(description: PositionGuide.line)
    @OperationParam(aliases: ["row"])
    var line: Int

    /// The character offset of the position in its line, or `nil` when the
    /// model does not know it.
    @Guide(description: PositionGuide.character)
    @OperationParam(aliases: ["column", "col"])
    var character: Int?

    /// The name of the symbol at the position, or `nil`.
    @Guide(description: PositionGuide.symbol)
    @OperationParam(aliases: ["name", "identifier"])
    var symbol: String?
}

extension GetHoverOperation {
    /// Calls `hover(filePath:line:character:)`.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<PositionedResult<HoverResult>> {
        try await ToolSupport.outcome(in: context, file: file, line: line, character: character, symbol: symbol) { path, position in
            try await context.operating.hover(filePath: path, line: position.line, character: position.character)
        }
    }
}
