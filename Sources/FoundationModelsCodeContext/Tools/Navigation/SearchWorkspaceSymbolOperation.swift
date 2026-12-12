import FoundationModels
import Operations

/// The `search workspace_symbol` operation, a field of the group `code`.
///
/// It finds the symbols of the workspace whose name matches a query. The
/// language server answers the query, so the list is empty when no language
/// server runs.
@Generable
@Operation(
    verb: "search",
    noun: "workspace_symbol",
    description: "Find the symbols of the workspace whose name matches the query.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct SearchWorkspaceSymbolOperation {
    /// The text to search for.
    @Guide(description: "The name, or a part of the name, of the symbols to find in the workspace.")
    @OperationParam(aliases: ["name", "symbol"])
    var query: String

    /// The maximum number of symbols, or `nil` for each symbol.
    @Guide(description: ParameterGuide.maxResults)
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

extension SearchWorkspaceSymbolOperation {
    /// Keeps the first symbols of an engine result.
    ///
    /// - Parameters:
    ///   - result: The engine result.
    ///   - count: The most symbols to keep, from 1, or `nil` for each symbol.
    /// - Returns: The result with the first `count` symbols, in their order.
    static func capped(_ result: WorkspaceSymbolsResult, to count: Int?) -> WorkspaceSymbolsResult {
        WorkspaceSymbolsResult(
            symbols: Array(result.symbols.prefix(count ?? CodeContextGraphResolver.allMatches)),
            notSupportedReason: result.notSupportedReason)
    }

    /// Calls `workspaceSymbols(query:)` and keeps the first `maxResults`
    /// symbols. A `maxResults` below 1 gives `INVALID_PAGE_SIZE` before the
    /// engine call, as the page size of the endpoint does.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or the shared code of a count that the
    ///   call cannot keep.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<WorkspaceSymbolsResult> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.requireCount(maxResults)
            return Self.capped(try await context.operating.workspaceSymbols(query: query), to: maxResults)
        }
    }
}
