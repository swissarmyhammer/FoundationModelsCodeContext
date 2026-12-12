import FoundationModelsExtras
import FoundationModelsMetadataRegistry

/// A symbol of the index as an item of the one search of
/// FoundationModelsMetadataRegistry, for `searchSymbols`.
///
/// The item has short metadata only: the keys `name`, `qualifiedName`,
/// `kind` (the kind in lower case, for example `kind:function`) and `path`,
/// and the stable id of the symbol. It has no body, thus only the trigram
/// signal of the short texts and the tests of a query rank and select it,
/// not BM25 or an embedding: the right signals for a name.
///
/// It holds the symbol of the index, not a `Symbol` object of the graph,
/// because an object holds the resolver, and the resolver holds the catalog.
struct CodeContextGraphCatalogSymbol: SearchableMetadata {
    /// The filter key of the qualified name.
    static let qualifiedNameKey = "qualifiedName"

    /// The filter key of the kind.
    static let kindKey = "kind"

    /// The filter key of the path of the file.
    static let pathKey = "path"

    /// The symbol of the index, with 0-based lines.
    let symbol: SymbolLocation

    /// The stable id of the symbol, as the `Symbol` object has it.
    let id: String

    /// Makes the item of one symbol of the index.
    ///
    /// - Parameter symbol: The symbol, with 0-based lines.
    init(_ symbol: SymbolLocation) {
        self.symbol = symbol
        id = CodeContextGraphSymbol.stableID(of: symbol).text
    }

    /// Makes the item of one match of the fuzzy search of the tool operation
    /// `search symbols`, so that the filter of the operation tests the same
    /// keys as the filter of `searchSymbols`.
    ///
    /// - Parameter match: The match. The item has no column and no end, which
    ///   a filter does not test.
    init(_ match: SearchSymbolMatch) {
        self.init(
            SymbolLocation(
                name: match.name, qualifiedPath: match.qualifiedPath, kind: match.kind, filePath: match.filePath,
                startLine: match.startLine, startColumn: 0, endLine: match.startLine, endColumn: 0, detail: nil,
                source: match.source))
    }

    /// The text of the item: the qualified name.
    ///
    /// - Returns: The qualified name.
    func renderBlock() -> String {
        symbol.qualifiedPath
    }

    /// The body of the item: none, thus the item has no long text.
    ///
    /// - Parameter block: The output of ``renderBlock()``.
    /// - Returns: `nil`.
    func renderBody(from block: String) -> String? {
        nil
    }

    /// The keys and the values that the field terms of a query test.
    var searchMetadata: SearchMetadata {
        SearchMetadata([
            SearchMetadata.Key.name: .text(symbol.name),
            Self.qualifiedNameKey: .text(symbol.qualifiedPath),
            Self.kindKey: .text(CodeContextGraphSymbolKind(symbol.kind).rawValue.lowercased()),
            Self.pathKey: .text(symbol.filePath),
        ])
    }
}

/// The one catalog of the symbols of the index of an endpoint, for the
/// standard search `searchSymbols`.
///
/// The catalog keeps one searcher of FoundationModelsMetadataRegistry for the
/// life of the endpoint, as the registry asks: a new searcher for each query
/// would index each symbol again, and a cursor of `searchPage` expects the
/// same catalog on its next page. The catalog reads the symbols of the index
/// again only when the change log of the index has a newer change than the
/// last read, and gives them to `update(items:)`, which keeps each item that
/// did not change.
actor CodeContextGraphSymbolCatalog {
    /// The plural of the items, for the one corrective of the registry for a
    /// search that asks for the Trash.
    static let nouns = "symbols"

    /// The searcher of the symbols, with the retrieval tier only: it never
    /// asks a model.
    private let searcher = MetadataSearcher<CodeContextGraphCatalogSymbol>(
        items: [], mode: .retrieval, nouns: nouns)

    /// The cursor of the change log at the last read of the symbols, or
    /// `nil` before the first read.
    private var loadedCursor: String?

    /// Gives the searcher over the symbols of the index at a change.
    ///
    /// The caller reads the cursor before the symbols, thus a change after
    /// the cursor makes the next call read the symbols again.
    ///
    /// - Parameters:
    ///   - cursor: The cursor of the newest change of the change log of the
    ///     index.
    ///   - symbols: Reads each symbol of the index.
    /// - Returns: The searcher, with the symbols of the index at `cursor` or
    ///   later.
    /// - Throws: The error of `symbols`.
    func searcher(
        at cursor: String, symbols: @Sendable () async throws -> [SymbolLocation]
    ) async throws -> MetadataSearcher<CodeContextGraphCatalogSymbol> {
        if cursor != loadedCursor {
            await searcher.update(items: try await symbols().map(CodeContextGraphCatalogSymbol.init))
            loadedCursor = cursor
        }
        return searcher
    }
}
