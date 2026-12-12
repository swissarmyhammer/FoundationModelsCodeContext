import FoundationModels
import Operations

/// The `find duplicates` operation, a field of the group `code`.
///
/// It finds the code chunks that are near-duplicates of each other.
@Generable
@Operation(
    verb: "find",
    noun: "duplicates",
    description: "Find the code chunks that are near-duplicates of each other. You can compare the chunks of one file only.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct FindDuplicatesOperation {
    /// The file to compare, or `nil` for all the files.
    @Guide(description: ParameterGuide.file)
    @OperationParam(aliases: ["path", "filePath", "filename"])
    var file: String?

    /// The minimum similarity of a pair, or `nil` for the default.
    @Guide(description: "The minimum similarity of a pair of chunks, from 0.0 to 1.0.")
    @OperationParam(aliases: ["threshold", "similarity"])
    var minSimilarity: Double?

    /// The minimum size of a chunk, or `nil` for the default.
    @Guide(description: "The minimum size, in bytes, of a chunk to compare.")
    @OperationParam(aliases: ["minBytes", "minSize"])
    var minChunkBytes: Int?

    /// The maximum number of duplicates for one chunk, or `nil` for the
    /// default.
    @Guide(description: "The maximum number of duplicates to give for one chunk.")
    @OperationParam(aliases: ["perChunk"])
    var maxPerChunk: Int?

    /// The maximum number of pairs of near copies, or `nil` for each pair:
    /// the `first` of the `findDuplicates` query of the endpoint.
    @Guide(description: "The maximum number of pairs of near copies to give. Each pair comes one time.")
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

/// One pair of near copies: a chunk, and one near copy of it.
struct DuplicatePair: Sendable, Equatable {
    /// The chunk that the copy was compared against.
    let source: DuplicateChunkRef

    /// The near copy of ``source``, with its similarity.
    let copy: DuplicateMatch
}

extension FindDuplicatesOperation {
    /// Gives each pair of near copies of the groups of the engine one time.
    /// The `findDuplicates` query of the `codeContext` endpoint and the tool
    /// operation both count and cap this one list, so that `first` and
    /// `maxResults` count the same pairs on both surfaces.
    ///
    /// - Parameter groups: The groups of the engine: each chunk with its
    ///   near copies.
    /// - Returns: The pairs, in the order of the engine. The engine gives a
    ///   pair from each of its two chunks, and the list keeps the first.
    static func pairs(of groups: [DuplicateGroup]) -> [DuplicatePair] {
        var seen: Set<Set<String>> = []
        return groups.flatMap { group in
            group.duplicates.map { copy in DuplicatePair(source: group.source, copy: copy) }
        }.filter { pair in seen.insert([pair.source.pairID, pair.copy.chunk.pairID]).inserted }
    }

    /// Gives the groups of a list of pairs: one group for each source chunk,
    /// in the order of the first pair of the chunk.
    ///
    /// - Parameter pairs: The pairs, as `pairs(of:)` gives them.
    /// - Returns: The groups, each with the copies of its chunk in the order
    ///   of the pairs.
    static func groups(of pairs: [DuplicatePair]) -> [DuplicateGroup] {
        var order: [String] = []
        var sources: [String: DuplicateChunkRef] = [:]
        var copies: [String: [DuplicateMatch]] = [:]
        for pair in pairs {
            let id = pair.source.pairID
            if sources[id] == nil {
                order.append(id)
                sources[id] = pair.source
            }
            copies[id, default: []].append(pair.copy)
        }
        return order.compactMap { id in
            sources[id].map { source in DuplicateGroup(source: source, duplicates: copies[id] ?? []) }
        }
    }

    /// Calls `findDuplicates(file:minSimilarity:minChunkBytes:maxPerChunk:)`
    /// and keeps the first `maxResults` pairs of near copies (`pairs(of:)`),
    /// grouped by their source chunk. A `maxResults` or a `maxPerChunk` below
    /// 1 gives `INVALID_PAGE_SIZE` before the engine call, and a `file` is
    /// read as the endpoint reads its `path`
    /// (`CodeContextToolContext.sessionPath(of:)`).
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or the shared code of a count or a path
    ///   that the call cannot use.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<FindDuplicatesResult> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.requireCount(maxResults)
            try CodeContextGraphPaging.requireCount(maxPerChunk)
            let result = try await context.operating.findDuplicates(
                file: try file.map { file in try context.sessionPath(of: file) },
                minSimilarity: minSimilarity ?? CodeContextDefaults.duplicateMinSimilarity,
                minChunkBytes: minChunkBytes ?? CodeContextDefaults.duplicateMinChunkBytes,
                maxPerChunk: maxPerChunk ?? CodeContextDefaults.duplicateMaxPerChunk
            )
            let kept = Array(Self.pairs(of: result.groups).prefix(maxResults ?? CodeContextGraphResolver.allMatches))
            return FindDuplicatesResult(
                scope: result.scope, groups: Self.groups(of: kept), sourceChunks: result.sourceChunks,
                comparedChunks: result.comparedChunks)
        }
    }
}

private extension DuplicateChunkRef {
    /// The id of the chunk in a pair: its file, its lines and its symbol
    /// path. Two chunks that share these share one place in the code.
    var pairID: String {
        "\(filePath):\(startLine)-\(endLine)#\(symbolPath)"
    }
}
