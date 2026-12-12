import FoundationModels
import FoundationModelsExtras
import Operations

/// The `search code` operation of the `code`
/// tool.
///
/// It finds the code chunks that are near a free-text query. The rank uses the
/// words of the text and the meaning of the text. It gives one standard page
/// of the hits.
@Generable
@Operation(
    verb: "search",
    noun: "code",
    description: "Find the code chunks that are near a free-text query. The rank uses the words of the text and the meaning of the text.",
    isReadOnly: true,
    exposure: .both
)
internal struct SearchCodeOperation {
    /// The text to search for.
    @Guide(description: ParameterGuide.query)
    @OperationParam(aliases: ["text", "q"])
    var query: String

    /// The number of hits over all the pages, or `nil` for the default.
    @Guide(description: "The number of hits to rank, over all the pages.")
    @OperationParam(aliases: ["maxResults", "k"])
    var topK: Int?

    /// The most hits of the page, or `nil` for the default size.
    @Guide(description: ListPaging.limitText)
    @OperationParam(aliases: ["first"])
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: ListPaging.cursorText)
    @OperationParam(aliases: ["after"])
    var cursor: String?
}

extension SearchCodeOperation {
    /// Calls `searchCode(query:topK:weights:)` and gives one page of the
    /// hits, in the order of the selection model.
    ///
    /// The page has no `total`: the hits are the top of the rank, not each
    /// chunk that matches. A `topK` below 1 gives `INVALID_PAGE_SIZE` before
    /// the engine call.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The page, or a corrective message, or the shared code of a
    ///   page that the call cannot give.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<SearchCodePage> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.requireCount(topK)
            let count = topK ?? CodeContextDefaults.searchTopK
            let result = try await context.operating.searchCode(
                query: query, topK: count, weights: CodeContextDefaults.searchWeights)
            let page = try CodeContextGraphPaging.uncountedPage(
                of: result.hits, id: \.hit.id, first: limit, after: cursor, list: pageList(topK: count))
            return SearchCodePage(result: result, page: page)
        }
    }

    /// The identity of the list of one call, for its cursors: the query and
    /// the number of hits change the set of the hits.
    ///
    /// - Parameter topK: The number of hits of the call.
    /// - Returns: The identity of the list.
    private func pageList(topK: Int) -> PageList {
        PageList(Self.opString, parts: ["query=\(query)", "topK=\(topK)"])
    }
}

/// One page of the hits of `search code`, with the facts of the whole search.
///
/// It encodes as the page (`items`, `nextCursor`), then `query`, and
/// `indexingProgress` when the embedding layer is not complete.
internal struct SearchCodePage: Encodable, Sendable {
    /// The whole result of the search, for its query and its progress note.
    let result: SearchCodeResult

    /// The page of the hits.
    let page: Page<SearchCodeMatch>

    /// The keys that this type adds to the page.
    private enum CodingKeys: String, CodingKey {
        case query
        case indexingProgress
    }

    /// Encodes the page, the query, and the progress note when there is one.
    ///
    /// - Parameter encoder: The encoder that receives the page.
    /// - Throws: The error that `encoder` throws.
    func encode(to encoder: any Encoder) throws {
        try page.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(result.query, forKey: .query)
        try container.encodeIfPresent(result.indexingProgress, forKey: .indexingProgress)
    }
}
