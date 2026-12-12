import FoundationModels
import FoundationModelsExtras
import FoundationModelsMetadataRegistry
import Operations

/// The `search symbols` operation of the `code`
/// tool.
///
/// It finds the symbols whose name is near `query`, with a fuzzy match, and
/// can keep only the symbols of one kind, or the symbols that pass a filter
/// in the one filter syntax. It gives one standard page of the matches. The
/// tool resolves the singular `search symbol` to it.
@Generable
@Operation(
    verb: "search",
    noun: "symbols",
    description: "Find the symbols whose name is near the query, with a fuzzy match. You can keep only one kind of symbol, or the symbols that pass a filter.",
    isReadOnly: true,
    exposure: .both
)
internal struct SearchSymbolsOperation {
    /// The text to search for.
    @Guide(description: ParameterGuide.query)
    @OperationParam(aliases: ["name", "symbol"])
    var query: String

    /// The kind of symbol to keep, or `nil` for all kinds.
    @Guide(
        description: "The kind of symbol to keep: function, method, type or other. If you do not give a kind, all kinds are kept.",
        .anyOf(["function", "method", "type", "other"])
    )
    @OperationParam(aliases: ["symbolKind", "type"])
    var kind: String?

    /// The filter that a symbol must pass, or `nil` for none.
    @Guide(description: ParameterGuide.symbolFilter)
    var filter: String?

    /// The maximum number of matches over all the pages, or `nil` for the
    /// default.
    @Guide(description: "The maximum number of matches to rank, over all the pages.")
    @OperationParam(aliases: ["max"])
    var maxResults: Int?

    /// The most matches of the page, or `nil` for the default size.
    @Guide(description: ListPaging.limitText)
    @OperationParam(aliases: ["first"])
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: ListPaging.cursorText)
    @OperationParam(aliases: ["after"])
    var cursor: String?
}

extension SearchSymbolsOperation {
    /// The allowed names of `kind`, and the symbol kind of each name.
    static let kindChoices = ToolSupport.choiceTable(for: SymbolMetaType.self)

    /// Calls `searchSymbol(query:kind:maxResults:)` and gives one page of the
    /// matches, in the order of the engine.
    ///
    /// A `maxResults` below 1 gives `INVALID_PAGE_SIZE` before the engine
    /// call. A `filter` keeps the matches that pass it, before the cap of
    /// `maxResults`, as the argument `filter` of the `searchSymbols` query of
    /// the `codeContext` endpoint does.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The page, or a corrective message, or the shared code of a
    ///   page that the call cannot give, or of a filter that does not parse.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<Page<SearchSymbolMatch>> {
        let parse = ToolSupport.parseOptionalChoice(kind, choices: Self.kindChoices, parameter: "kind")
        return try await ToolSupport.outcome(after: parse) { symbolKind in
            try CodeContextGraphPaging.requireCount(maxResults)
            let most = maxResults ?? CodeContextDefaults.maxQueryResults
            let test = try CodeContextGraphResolver.filterText(filter).map { text in
                try SearchQuery(parsing: text, timeZone: .current)
            }
            let matches = try await context.operating.searchSymbol(
                query: query, kind: symbolKind, maxResults: test == nil ? most : CodeContextGraphResolver.allMatches)
            let kept = test.map { filter in Self.matches(matches, passing: filter, most: most) } ?? matches
            return try CodeContextGraphPaging.page(
                of: kept, id: Self.pageID(of:), first: limit, after: cursor,
                list: pageList(kind: symbolKind, maxResults: most))
        }
    }

    /// Keeps the best matches that pass a filter.
    ///
    /// - Parameters:
    ///   - matches: The matches of the engine, the best first.
    ///   - filter: The filter in the one filter syntax.
    ///   - most: The most matches to keep.
    /// - Returns: The first `most` matches that pass `filter`, in their order.
    private static func matches(
        _ matches: [SearchSymbolMatch], passing filter: SearchQuery, most: Int
    ) -> [SearchSymbolMatch] {
        Array(matches.lazy.filter { match in filter.matches(CodeContextGraphCatalogSymbol(match)) }.prefix(most))
    }

    /// The identity of the list of one call, for its cursors: the query, the
    /// kind, the filter and the maximum change the set of the matches.
    ///
    /// - Parameters:
    ///   - kind: The kind that the call keeps, or `nil` for all kinds.
    ///   - maxResults: The maximum number of matches of the call.
    /// - Returns: The identity of the list.
    private func pageList(kind: SymbolMetaType?, maxResults: Int) -> PageList {
        PageList(
            Self.opString,
            parts: [
                "query=\(query)", "kind=\(kind?.rawValue ?? "")", "filter=\(filter ?? "")",
                "maxResults=\(maxResults)",
            ])
    }

    /// The id of a match in its list: its file, its line, its path and the
    /// layer that gave it, so two matches of one list never share an id.
    ///
    /// - Parameter match: The match.
    /// - Returns: The id.
    private static func pageID(of match: SearchSymbolMatch) -> String {
        "\(match.filePath):\(match.startLine):\(match.qualifiedPath)#\(match.source.rawValue)"
    }
}
