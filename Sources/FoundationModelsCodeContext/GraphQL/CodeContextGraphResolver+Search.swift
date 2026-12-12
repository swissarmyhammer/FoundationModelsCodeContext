import Foundation
import FoundationModelsExtras
import FoundationModelsMetadataRegistry

// The resolvers of the search and analysis queries of the code graph of the
// `codeContext` endpoint: `searchSymbols`, `searchCode`, `workspaceSymbols`
// and `findDuplicates`. `grep`, `queryAst` and `blastRadius` are in
// `CodeContextGraphResolver+Analysis.swift`.

extension CodeContextGraphResolver {
    /// The name of the field `searchCode`, and of its list in the identity of
    /// each cursor.
    static let searchCodeField = "searchCode"

    /// The name of the field `workspaceSymbols`, and of its list in the
    /// identity of each cursor.
    static let workspaceSymbolsField = "workspaceSymbols"

    /// The list of `searchSymbols` in the identity of each cursor. The
    /// endpoint serves one folder, thus the list has no other part.
    static let searchSymbolsList = PageList(CodeContextGraphSearchSymbolsArguments.fieldName)

    /// Resolves `Query.searchSymbols`, the standard `search` of the `code`
    /// group.
    ///
    /// The symbols are the hits of the one search of
    /// FoundationModelsMetadataRegistry (`searchPage`) over the catalog of
    /// each symbol of the index, in the order of the registry, with no
    /// score. A plain word of the query finds a symbol by its short texts:
    /// a word of the text is the query word, contains it, or is one edit
    /// from it, thus a one-letter word finds only an equal word. A query
    /// with no plain word gives each symbol that passes its field terms and
    /// the filter. The fuzzy match of a name is the tool operation
    /// `search symbols` and the field `symbol(name:)`. `kind` is the term
    /// `kind:<kind>` of the filter. `maxResults` keeps only the best matches
    /// of the whole list, and the pages cut that list.
    ///
    /// - Parameter arguments: The query, the filter, the kind, the most
    ///   matches and the page.
    /// - Returns: One page of the symbols, with the count of the matches and
    ///   the keys that no symbol has.
    /// - Throws: `SearchQueryError` for a query or a filter that does not
    ///   parse, `PageError` for a size below 1 or a text that is not a cursor
    ///   of the same query, filter and list, and the error of the operation.
    func searchSymbols(
        context _: CodeContextGraphContext, arguments: CodeContextGraphSearchSymbolsArguments
    ) async throws -> Page<CodeContextGraphSymbol> {
        try CodeContextGraphPaging.requireCount(arguments.maxResults)
        let query = try SearchQuery(parsing: arguments.query, timeZone: .current)
        let filter = try arguments.filterWithKind.map { text in try SearchQuery(parsing: text, timeZone: .current) }
        let operating = operating
        let searcher = try await symbolCatalog.searcher(at: try await changeLog.cursor(for: .trusted)) {
            try await operating.allSymbols()
        }
        guard let cap = arguments.maxResults else {
            let page = try await searcher.searchPage(
                query: query, filter: filter, first: arguments.first, after: arguments.after,
                list: Self.searchSymbolsList, snippet: nil)
            return page.map { hit in CodeContextGraphSymbol(hit.item.symbol, resolver: self) }
        }
        let ranked = try await searcher.searchPage(
            query: query, filter: filter, first: cap, after: nil, list: Self.searchSymbolsList, snippet: nil)
        return try cappedSymbolPage(of: ranked, arguments: arguments, cap: cap)
    }

    /// Cuts one page from the best matches of a search, which `maxResults`
    /// kept.
    ///
    /// - Parameters:
    ///   - ranked: The one page of the search that holds the best matches.
    ///   - arguments: The arguments of the field, for the page and the
    ///     identity of the list.
    ///   - cap: The most matches of the list.
    /// - Returns: The page, with the count of the matches that the cap kept
    ///   and the keys that no symbol has.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list.
    private func cappedSymbolPage(
        of ranked: Page<SearchHit<CodeContextGraphCatalogSymbol>>,
        arguments: CodeContextGraphSearchSymbolsArguments, cap: Int
    ) throws -> Page<CodeContextGraphSymbol> {
        try CodeContextGraphPaging.page(
            of: ranked.items.map { hit in CodeContextGraphSymbol(hit.item.symbol, resolver: self) }, id: \.id.text,
            first: arguments.first, after: arguments.after, list: arguments.list(cappedAt: cap)
        ).withUnknownKeys(ranked.unknownKeys)
    }

    /// The text of a filter, trimmed at the ends, or `nil` for a filter that
    /// is `nil` or blank: a blank filter is no filter.
    ///
    /// - Parameter filter: The filter, or `nil`.
    /// - Returns: The text to parse, or `nil`.
    static func filterText(_ filter: String?) -> String? {
        guard let text = filter?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        return text
    }

    /// Resolves `Query.searchCode`.
    ///
    /// The chunks are the hits of one search of the default top-K, in the
    /// order of the selection model. The page has no count: the top-K list
    /// is not each chunk that matches.
    ///
    /// - Parameter arguments: The query, the number of hits to rank and the
    ///   page.
    /// - Returns: One page of the chunks, with a null `total`.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func searchCode(
        context _: CodeContextGraphContext, arguments: CodeContextGraphSearchCodeArguments
    ) async throws -> Page<CodeContextGraphCodeMatch> {
        try CodeContextGraphPaging.requireCount(arguments.topK)
        let result = try await operating.searchCode(
            query: arguments.query, topK: arguments.rankedCount, weights: CodeContextDefaults.searchWeights)
        return try CodeContextGraphPaging.uncountedPage(
            of: result.hits.map { hit in CodeContextGraphCodeMatch(hit, resolver: self) }, id: \.pageID,
            first: arguments.first, after: arguments.after, list: arguments.list)
    }

    /// Resolves `Query.workspaceSymbols`.
    ///
    /// The symbols are the answers of the language servers to
    /// `workspace/symbol`, in their order, each one that the outline of its
    /// file holds. With no running server, the page is empty.
    ///
    /// - Parameter arguments: The query and the page.
    /// - Returns: One page of the symbols.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func workspaceSymbols(
        context _: CodeContextGraphContext, arguments: CodeContextGraphQueryArguments
    ) async throws -> Page<CodeContextGraphSymbol> {
        let answers = try await operating.workspaceSymbols(query: arguments.query).symbols
        let symbols = try await indexedSymbols(at: answers.map { answer in (answer.filePath, answer.range.start.line) })
        return try CodeContextGraphPaging.page(
            of: symbols, id: \.id.text, first: arguments.first, after: arguments.after,
            list: arguments.list(of: Self.workspaceSymbolsField))
    }

    /// Resolves `Query.findDuplicates`.
    ///
    /// Each pair of near copies comes one time, in the order of the engine:
    /// the engine gives a pair from each of its two chunks, and the page
    /// keeps the first. The page has no count: the engine keeps only the
    /// best copies of each chunk.
    ///
    /// - Parameter arguments: The file, the lowest similarity, the smallest
    ///   chunk, the most copies for one chunk and the page.
    /// - Returns: One page of the pairs, with a null `total`.
    /// - Throws: `CodeContextGraphError.invalidPath` for a path that is not
    ///   valid, `PageError` for a size below 1 or a text that is not a cursor
    ///   of the list, and the error of the operation.
    func findDuplicates(
        context _: CodeContextGraphContext, arguments: CodeContextGraphDuplicatesArguments
    ) async throws -> Page<CodeContextGraphDuplicate> {
        try CodeContextGraphPaging.requireCount(arguments.maxPerChunk)
        let file = try arguments.path.map(relativePath(of:))
        let result = try await operating.findDuplicates(
            file: file, minSimilarity: arguments.similarityFloor, minChunkBytes: arguments.chunkBytesFloor,
            maxPerChunk: arguments.copiesPerChunk)
        return try CodeContextGraphPaging.uncountedPage(
            of: duplicatePairs(of: result.groups), id: \.pageID, first: arguments.first, after: arguments.after,
            list: arguments.list(file: file))
    }

    /// Gives each pair of near copies of the groups of the engine one time
    /// (`FindDuplicatesOperation.pairs(of:)`).
    ///
    /// - Parameter groups: The groups of the engine: each chunk with its
    ///   near copies.
    /// - Returns: The pairs, in the order of the engine. A pair that an
    ///   earlier group gave from its other chunk is left out.
    func duplicatePairs(of groups: [DuplicateGroup]) -> [CodeContextGraphDuplicate] {
        FindDuplicatesOperation.pairs(of: groups).map { pair in
            CodeContextGraphDuplicate(
                similarity: pair.copy.similarity, a: CodeContextGraphCodeMatch(pair.source, resolver: self),
                b: CodeContextGraphCodeMatch(pair.copy.chunk, resolver: self))
        }
    }

    /// Gives the graph symbol of each place of the index that starts a
    /// symbol: the symbol of the outline of the file that starts at the line.
    ///
    /// - Parameter places: Each place: the path of the file, and the 0-based
    ///   first line of the symbol.
    /// - Returns: The symbols, in the order of the places, each one time. A
    ///   place that no symbol of the outline starts at is left out.
    /// - Throws: The error of the operation.
    func indexedSymbols(at places: [(path: String, line: Int)]) async throws -> [CodeContextGraphSymbol] {
        let outlines = try await outlineSymbols(ofFiles: Set(places.map(\.path)))
        var seen: Set<String> = []
        return places.compactMap { place in outlines[place.path]?[place.line] }.filter { symbol in
            seen.insert(symbol.id.text).inserted
        }
    }
}
