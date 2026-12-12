import FoundationModelsExtras
import GraphQL
import Graphiti

// The object types and the arguments of the search and analysis queries of
// the `codeContext` endpoint: `searchSymbols`, `searchCode`,
// `workspaceSymbols`, `grep`, `findDuplicates`, `queryAst` and `blastRadius`.

// MARK: - The edges of a place in the code

/// An object of the graph with a `file` edge: the one body of that edge for
/// each object that has it, so the edge cannot differ between two objects.
/// A `Symbol`, a `CallEdge`, a `BlastRadiusFile` and each
/// ``CodeContextGraphPlace`` have it.
protocol CodeContextGraphFileEdge: Sendable {
    /// The path of the file, relative to the session folder.
    var path: String { get }

    /// The resolver of the edges.
    var resolver: CodeContextGraphResolver { get }
}

extension CodeContextGraphFileEdge {
    /// Resolves the `file` edge.
    ///
    /// - Returns: The file at ``path``.
    func file(context _: CodeContextGraphContext, arguments _: NoArguments) -> CodeContextGraphFile {
        CodeContextGraphFile(path: path, resolver: resolver)
    }
}

/// A place in the code that the graph gives, with the edges to its file and
/// to the symbol that holds it, so the graph does not dead-end: a `Location`,
/// a `CodeMatch`, a `GrepMatch` and an `AstMatch`.
protocol CodeContextGraphPlace: CodeContextGraphFileEdge {
    /// The 1-based line that the `symbol` edge looks up: the first line of
    /// the place.
    var anchorLine: Int { get }
}

extension CodeContextGraphPlace {
    /// Resolves the `symbol` edge.
    ///
    /// - Returns: The narrowest symbol of the file that holds the first line
    ///   of the place, or `nil` when no symbol of the index holds it.
    /// - Throws: The error of the operation.
    func symbol(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> CodeContextGraphSymbol? {
        try await resolver.narrowestSymbol(inFile: path, holding: ToolCoordinates.zeroBased(line: anchorLine))
    }
}

// MARK: - Object types

/// The `CodeMatch` object: one chunk of code that a search or a duplicate
/// gives. It has no score: the place of a match in its list is its rank.
struct CodeContextGraphCodeMatch: CodeContextGraphPlace {
    /// The path of the file, relative to the session folder.
    let path: String

    /// The 1-based first line of the chunk.
    let startLine: Int

    /// The 1-based last line of the chunk.
    let endLine: Int

    /// The source text of the chunk.
    let text: String

    /// The qualified symbol path of the chunk. The schema does not give it:
    /// it tells two chunks of the same lines apart in a page.
    let symbolPath: String

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// The 1-based line that the `symbol` edge looks up.
    var anchorLine: Int {
        startLine
    }

    /// The id of the match in a page: its path, its lines and its symbol
    /// path.
    var pageID: String {
        "\(path):\(startLine)-\(endLine)#\(symbolPath)"
    }

    /// Makes the object of a chunk of the index.
    ///
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - startLine: The 0-based first line of the engine.
    ///   - endLine: The 0-based last line of the engine.
    ///   - text: The source text of the chunk.
    ///   - symbolPath: The qualified symbol path of the chunk.
    ///   - resolver: The resolver of the edges.
    init(
        path: String, startLine: Int, endLine: Int, text: String, symbolPath: String,
        resolver: CodeContextGraphResolver
    ) {
        self.path = path
        self.startLine = ToolCoordinates.oneBased(line: startLine)
        self.endLine = ToolCoordinates.oneBased(line: endLine)
        self.text = text
        self.symbolPath = symbolPath
        self.resolver = resolver
    }

    /// Makes the object of a hit of `searchCode`.
    ///
    /// - Parameters:
    ///   - hit: The hit.
    ///   - resolver: The resolver of the edges.
    init(_ hit: SearchCodeMatch, resolver: CodeContextGraphResolver) {
        self.init(
            path: hit.filePath, startLine: hit.startLine, endLine: hit.endLine, text: hit.text,
            symbolPath: hit.symbolPath, resolver: resolver)
    }

    /// Makes the object of one chunk of a duplicate.
    ///
    /// - Parameters:
    ///   - chunk: The chunk.
    ///   - resolver: The resolver of the edges.
    init(_ chunk: DuplicateChunkRef, resolver: CodeContextGraphResolver) {
        self.init(
            path: chunk.filePath, startLine: chunk.startLine, endLine: chunk.endLine, text: chunk.text,
            symbolPath: chunk.symbolPath, resolver: resolver)
    }
}

/// The `GrepMatch` object: the start of one match of a regular expression.
struct CodeContextGraphGrepMatch: CodeContextGraphPlace {
    /// The path of the file, relative to the session folder.
    let path: String

    /// The 1-based line of the start of the match.
    let line: Int

    /// The 1-based UTF-16 column of the start of the match.
    let column: Int

    /// The text of the line of the start of the match.
    let text: String

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// The 1-based line that the `symbol` edge looks up.
    var anchorLine: Int {
        line
    }

    /// The id of the match in a page: its path, its line and its column.
    var pageID: String {
        "\(path):\(line):\(column)"
    }
}

/// The `Duplicate` object: two chunks of code that are near copies.
struct CodeContextGraphDuplicate: Sendable {
    /// The cosine similarity of the two chunks, from 0 to 1.
    let similarity: Double

    /// The chunk that the search compared from.
    let a: CodeContextGraphCodeMatch

    /// The near copy of ``a``.
    let b: CodeContextGraphCodeMatch

    /// The id of the pair in a page: the ids of its two chunks.
    var pageID: String {
        "\(a.pageID)|\(b.pageID)"
    }
}

/// The `AstMatch` object: one match of a tree-sitter query, from the start
/// of its first capture to the end of its last capture.
struct CodeContextGraphASTMatch: CodeContextGraphPlace {
    /// The path of the file, relative to the session folder.
    let path: String

    /// The 1-based line of the start of the match.
    let startLine: Int

    /// The 1-based UTF-16 column of the start of the match.
    let startColumn: Int

    /// The 1-based line of the end of the match.
    let endLine: Int

    /// The 1-based UTF-16 column of the end of the match: the column after
    /// its last character.
    let endColumn: Int

    /// Each capture of the match, in the order of the query: a JSON array of
    /// objects with `name`, `kind`, `text`, `startLine`, `startColumn`,
    /// `endLine` and `endColumn`, each line and each column 1-based.
    let captures: Map

    /// The source text of the match.
    let text: String

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// The 1-based line that the `symbol` edge looks up.
    var anchorLine: Int {
        startLine
    }

    /// The id of the match in a page: its path and its range.
    var pageID: String {
        "\(path):\(startLine):\(startColumn)-\(endLine):\(endColumn)"
    }
}

/// The `BlastRadiusFile` object: one file that a change can affect.
struct CodeContextGraphBlastRadiusFile: CodeContextGraphFileEdge {
    /// The path of the file, relative to the session folder.
    let path: String

    /// The first hop of a call edge at which the walk reached the file. The
    /// first hop is 1.
    let hops: Int

    /// The first symbol of the file that the walk reached, at ``hops``, or
    /// `nil` when the outline of the file does not hold it.
    let symbol: CodeContextGraphSymbol?

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver
}

/// The `BlastRadius` object: the files and the symbols that a change can
/// affect.
struct CodeContextGraphBlastRadius: Sendable {
    /// Each file that the walk reached, at its first hop, in the order of
    /// the walk.
    let files: [CodeContextGraphBlastRadiusFile]

    /// Each symbol that the walk reached, one time, in the order of the walk.
    let symbols: [CodeContextGraphSymbol]
}

// MARK: - Arguments

/// The arguments of `Query.searchSymbols`: the standard `search` of the
/// `code` group.
struct CodeContextGraphSearchSymbolsArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "searchSymbols"

    /// The query, in the one query syntax of each noun (the `QUERY.md` of
    /// FoundationModelsMetadataRegistry): its plain words rank the symbols
    /// by their names, and its field terms, for example `kind:function`,
    /// test them.
    let query: String

    /// The filter, in the one filter syntax of each noun, for example
    /// `kind:function`, or `nil` for none.
    let filter: String?

    /// The one kind of symbol to keep, or `nil` for each kind. The same as
    /// the term `kind:<kind>` of the filter, and the `kind` of the tool
    /// operation `search symbols`.
    let kind: CodeContextGraphSymbolKind?

    /// The most matches of the whole list, over all the pages, or `nil` for
    /// no cap. The `maxResults` of the tool operation `search symbols`.
    let maxResults: Int?

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The filter text that keeps only the symbols of ``kind``, in the one
    /// filter syntax: the filter, and the term of the kind.
    ///
    /// - Returns: The text to parse, or `nil` for no filter and no kind.
    var filterWithKind: String? {
        let terms = [
            CodeContextGraphResolver.filterText(filter),
            kind.map { kind in "\(CodeContextGraphCatalogSymbol.kindKey):\(kind.rawValue.lowercased())" },
        ].compactMap { term in term }
        return terms.isEmpty ? nil : terms.joined(separator: " ")
    }

    /// The identity of the capped list, for its cursors: the field, the
    /// query, the filter and the cap, each value that changes the set of the
    /// matches.
    ///
    /// - Parameter cap: The most matches of the list.
    /// - Returns: The identity of the list.
    func list(cappedAt cap: Int) -> PageList {
        PageList(
            Self.fieldName,
            parts: ["query=\(query)", "filter=\(filterWithKind ?? "")", "maxResults=\(cap)"])
    }
}

/// The arguments of `Query.searchCode`: a query, the number of hits to rank,
/// and a page.
struct CodeContextGraphSearchCodeArguments: Codable, Sendable {
    /// The text to search for.
    let query: String

    /// The number of hits to rank, over all the pages, or `nil` for the
    /// default. The `topK` of the tool operation `search code`.
    let topK: Int?

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The number of hits to rank: the argument, or the default.
    var rankedCount: Int {
        topK ?? CodeContextDefaults.searchTopK
    }

    /// The identity of the list, for its cursors: the field, the query and
    /// the number of hits, each value that changes the set of the hits.
    var list: PageList {
        PageList(CodeContextGraphResolver.searchCodeField, parts: ["query=\(query)", "topK=\(rankedCount)"])
    }
}

/// The arguments of `Query.workspaceSymbols`: a query and a page.
struct CodeContextGraphQueryArguments: Codable, Sendable {
    /// The text to search for.
    let query: String

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The identity of the list of these arguments in a field, for its
    /// cursors: the field and the query.
    ///
    /// - Parameter field: The name of the field.
    /// - Returns: The identity of the list.
    func list(of field: String) -> PageList {
        PageList(field, parts: ["query=\(query)"])
    }
}

/// The arguments of `Query.grep`.
struct CodeContextGraphGrepArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "grep"

    /// The regular expression, in ICU syntax.
    let pattern: String

    /// The file extensions of the languages to search, or `nil` for each
    /// language.
    let languages: [String]?

    /// The glob that the path of a file must match, or `nil` for each file.
    let glob: String?

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The identity of the list, for its cursors: the field, the pattern,
    /// the languages and the glob, each value that changes the set of the
    /// matches.
    var list: PageList {
        PageList(
            Self.fieldName,
            parts: [
                "pattern=\(pattern)", "languages=\((languages ?? []).sorted().joined(separator: ","))",
                "glob=\(glob ?? "")",
            ])
    }
}

/// The arguments of `Query.findDuplicates`.
struct CodeContextGraphDuplicatesArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "findDuplicates"

    /// The file whose chunks the search compares, or `nil` for each file.
    let path: String?

    /// The lowest similarity of a pair, or `nil` for the default.
    let minSimilarity: Double?

    /// The smallest size, in bytes, of a chunk to compare, or `nil` for the
    /// default.
    let minChunkBytes: Int?

    /// The most copies that the search keeps for one chunk, or `nil` for the
    /// default.
    let maxPerChunk: Int?

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The lowest similarity of a pair: the argument, or the default.
    var similarityFloor: Double {
        minSimilarity ?? CodeContextDefaults.duplicateMinSimilarity
    }

    /// The smallest size of a chunk: the argument, or the default.
    var chunkBytesFloor: Int {
        minChunkBytes ?? CodeContextDefaults.duplicateMinChunkBytes
    }

    /// The most copies for one chunk: the argument, or the default.
    var copiesPerChunk: Int {
        maxPerChunk ?? CodeContextDefaults.duplicateMaxPerChunk
    }

    /// The identity of the list, for its cursors: the field, the file, the
    /// lowest similarity, the smallest chunk and the copies for one chunk,
    /// each value that changes the set of the pairs.
    ///
    /// - Parameter file: The relative path of the file, or `nil` for each
    ///   file.
    /// - Returns: The identity of the list.
    func list(file: String?) -> PageList {
        PageList(
            Self.fieldName,
            parts: [
                "path=\(file ?? "")", "minSimilarity=\(similarityFloor)", "minChunkBytes=\(chunkBytesFloor)",
                "maxPerChunk=\(copiesPerChunk)",
            ])
    }
}

/// The arguments of `Query.queryAst`.
struct CodeContextGraphQueryASTArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "queryAst"

    /// The name of the language of the files to query, for example `swift`.
    let language: String

    /// The tree-sitter S-expression query.
    let query: String

    /// The one file to query, or `nil` for each file of the language.
    let path: String?

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The identity of the list, for its cursors: the field, the language,
    /// the query and the file, each value that changes the set of the
    /// matches.
    ///
    /// - Parameter file: The relative path of the file, or `nil` for each
    ///   file.
    /// - Returns: The identity of the list.
    func list(file: String?) -> PageList {
        PageList(Self.fieldName, parts: ["language=\(language)", "query=\(query)", "path=\(file ?? "")"])
    }
}

/// The arguments of `Query.blastRadius`.
struct CodeContextGraphBlastRadiusArguments: Codable, Sendable {
    /// The scope of the changes of the working tree.
    static let workingScope = "working"

    /// The files that change: paths relative to the session folder, or
    /// globs, or `nil` with a scope.
    let paths: [String]?

    /// The symbol that changes in the one path, or `nil` for each symbol of
    /// the files.
    let symbol: String?

    /// The scope of the changes: `working`, or a commit or a `<from>..<to>`
    /// range, or `nil` with paths.
    let scope: String?

    /// The most hops of the walk, or `nil` for the default.
    let maxHops: Int?
}
