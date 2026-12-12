import FoundationModels
import Operations

/// The `get references` operation, a field of the group `code`.
///
/// It finds each place that uses the symbol at a position.
@Generable
@Operation(
    verb: "get",
    noun: "references",
    description: "Find each place that uses the symbol at a position in a file.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetReferencesOperation {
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

    /// Whether the result also includes the declaration, or `nil` for the
    /// default.
    @Guide(description: "Whether the result also includes the declaration of the symbol.")
    @OperationParam(aliases: ["withDeclaration", "includeDecl"])
    var includeDeclaration: Bool?

    /// The maximum number of results, or `nil` for no limit.
    @Guide(description: ParameterGuide.maxResults)
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

extension GetReferencesOperation {
    /// Calls `references(filePath:line:character:includeDeclaration:maxResults:)`.
    ///
    /// `maxResults` goes to the engine after the check of
    /// `CodeContextGraphPaging.requireCount(_:)`: the engine reads `nil` as
    /// "give each result".
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<PositionedResult<ReferencesResult>> {
        try await ToolSupport.outcome(in: context, file: file, line: line, character: character, symbol: symbol) { path, position in
            try CodeContextGraphPaging.requireCount(maxResults)
            return try await context.operating.references(
                filePath: path,
                line: position.line,
                character: position.character,
                includeDeclaration: includeDeclaration ?? CodeContextDefaults.referencesIncludeDeclaration,
                maxResults: maxResults
            )
        }
    }
}
