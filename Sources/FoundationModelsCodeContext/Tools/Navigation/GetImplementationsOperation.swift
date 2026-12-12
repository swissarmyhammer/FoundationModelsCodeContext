import FoundationModels
import Operations

/// The `get implementations` operation, a field of the group `code`.
///
/// It finds each implementation of the symbol at a position.
@Generable
@Operation(
    verb: "get",
    noun: "implementations",
    description: "Find each implementation of the symbol at a position in a file.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetImplementationsOperation {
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

    /// Whether each location also gives its source text, or `nil` for the
    /// default.
    @Guide(description: ParameterGuide.includeSource)
    @OperationParam(aliases: ["withSource", "source"])
    var includeSource: Bool?

    /// The maximum number of results, or `nil` for the default.
    @Guide(description: ParameterGuide.maxResults)
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

extension GetImplementationsOperation {
    /// Calls `implementations(filePath:line:character:includeSource:maxResults:)`.
    /// A `maxResults` below 1 gives `INVALID_PAGE_SIZE` before the engine
    /// call.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<PositionedResult<ImplementationsResult>> {
        try await ToolSupport.outcome(in: context, file: file, line: line, character: character, symbol: symbol) { path, position in
            try CodeContextGraphPaging.requireCount(maxResults)
            return try await context.operating.implementations(
                filePath: path,
                line: position.line,
                character: position.character,
                includeSource: includeSource ?? CodeContextDefaults.includeSource,
                maxResults: maxResults ?? CodeContextDefaults.implementationsMaxResults
            )
        }
    }
}
