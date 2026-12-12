import FoundationModels
import Operations

/// The `list symbol` operation, a field of the group `code`.
///
/// It gives each symbol of one file, in the order of the file.
@Generable
@Operation(
    verb: "list",
    noun: "symbol",
    description: "Give each symbol of one file, with its location, in the order of the file, as `{ file, symbols }`.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct ListSymbolOperation {
    /// The file whose symbols to give.
    @Guide(description: ParameterGuide.file)
    @OperationParam(aliases: ["path", "filePath", "filename"])
    var file: String
}

extension ListSymbolOperation {
    /// Calls `listSymbols(file:)`, with the file read as the endpoint reads
    /// its `path` (`CodeContextToolContext.sessionPath(of:)`).
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<ListSymbolsResult> {
        try await ToolSupport.outcome {
            try await context.operating.listSymbols(file: try context.sessionPath(of: file))
        }
    }
}
