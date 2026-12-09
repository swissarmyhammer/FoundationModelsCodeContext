import FoundationModels
import FoundationModelsExtras
import Operations

/// The `search symbols` operation of the `code_search` tool and of the `code`
/// tool.
///
/// It finds the symbols whose name is near `query`, with a fuzzy match, and
/// can keep only the symbols of one kind. It gives one standard page of the
/// matches. The tool resolves the singular `search symbol` to it.
@Generable
@Operation(
    verb: "search",
    noun: "symbols",
    description: "Find the symbols whose name is near the query, with a fuzzy match. You can keep only one kind of symbol.",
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
    /// - Parameter context: The tool context.
    /// - Returns: The page, or a corrective message, or the shared code of a
    ///   page that the call cannot give.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<Page<SearchSymbolMatch>> {
        let parse = ToolSupport.parseOptionalChoice(kind, choices: Self.kindChoices, parameter: "kind")
        return try await ToolSupport.outcome(after: parse) { symbolKind in
            let most = maxResults ?? CodeContextDefaults.maxQueryResults
            let matches = try await context.operating.searchSymbol(query: query, kind: symbolKind, maxResults: most)
            return try CodeContextGraphPaging.page(
                of: matches, id: Self.pageID(of:), first: limit, after: cursor,
                list: pageList(kind: symbolKind, maxResults: most))
        }
    }

    /// The identity of the list of one call, for its cursors: the query, the
    /// kind and the maximum change the set of the matches.
    ///
    /// - Parameters:
    ///   - kind: The kind that the call keeps, or `nil` for all kinds.
    ///   - maxResults: The maximum number of matches of the call.
    /// - Returns: The identity of the list.
    private func pageList(kind: SymbolMetaType?, maxResults: Int) -> PageList {
        PageList(
            Self.opString, parts: ["query=\(query)", "kind=\(kind?.rawValue ?? "")", "maxResults=\(maxResults)"])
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
