import FoundationModels
import Operations

/// The `get symbol` operation, a field of the group `code`.
///
/// It finds the symbols whose name matches `query`, and gives the location and
/// the source text of each symbol.
@Generable
@Operation(
    verb: "get",
    noun: "symbol",
    description:
        "Find the symbols whose name matches the query, and give the location and the source text of each symbol. A `Class.member` query also finds a member that the class inherits from a base class, and a `module.Name` query finds `Name` in the file or directory `module`. With no match, `candidates` lists near names.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetSymbolOperation {
    /// The text to search for.
    @Guide(description: ParameterGuide.query)
    @OperationParam(aliases: ["name", "symbol"])
    var query: String

    /// The maximum number of results, or `nil` for the default.
    @Guide(description: ParameterGuide.maxResults)
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

extension GetSymbolOperation {
    /// Calls `getSymbol(query:maxResults:)`. A `maxResults` below 1 gives
    /// `INVALID_PAGE_SIZE` before the engine call.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<GetSymbolResult> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.requireCount(maxResults)
            return try await context.operating.getSymbol(
                query: query,
                maxResults: maxResults ?? CodeContextDefaults.maxQueryResults
            )
        }
    }
}
