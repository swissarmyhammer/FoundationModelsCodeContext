import FoundationModels
import Operations

/// The `query ast` operation, a field of the group `code`.
///
/// It runs a tree-sitter S-expression query on the files of one language, and
/// gives each match.
@Generable
@Operation(
    verb: "query",
    noun: "ast",
    description: "Run a tree-sitter S-expression query on the files of one language, and give each match with its captures.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct QueryAstOperation {
    /// The language of the files to query.
    @Guide(description: "The name of the language of the files to query, for example swift or rust.")
    @OperationParam(aliases: ["lang"])
    var language: String

    /// The S-expression query.
    ///
    /// The name of this parameter is not `query`, because `query` is the name
    /// of the symbol query and of the text query of this tool.
    @Guide(description: "A tree-sitter S-expression query, for example `(function_declaration) @function`.")
    @OperationParam(aliases: ["query", "sexp", "pattern"])
    var astQuery: String

    /// The one file to query, or `nil` for each file of the language.
    @Guide(description: ParameterGuide.queryAstFile)
    @OperationParam(aliases: ["path", "filePath", "filename"])
    var file: String?

    /// The maximum number of matches, or `nil` for the default.
    @Guide(description: ParameterGuide.maxResults)
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

extension QueryAstOperation {
    /// Keeps the matches of one file.
    ///
    /// The `queryAst` query of the `codeContext` endpoint keeps the matches
    /// of its `path` here too, thus the argument and the parameter are one
    /// action.
    ///
    /// - Parameters:
    ///   - result: The result of the engine for each file of the language.
    ///   - file: The path of the file, relative to the session folder, or
    ///     `nil` for each file.
    /// - Returns: The matches of `file`, or each match for no file, in the
    ///   order of the engine.
    static func matches(of result: QueryASTResult, inFile file: String?) -> [ASTMatch] {
        result.matches.filter { match in file.map { path in path == match.file } ?? true }
    }

    /// Calls `queryAST(language:query:options:)`.
    ///
    /// With a `file`, the engine call reads each match of the language, and
    /// the operation keeps the first `maxResults` matches of the file, so
    /// that the cap counts the matches of the file only. The `file` is read
    /// as the endpoint reads its `path` (`CodeContextToolContext.sessionPath(of:)`),
    /// and a `maxResults` below 1 gives `INVALID_PAGE_SIZE`, before the
    /// engine call.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<QueryASTResult> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.requireCount(maxResults)
            let most = maxResults ?? CodeContextDefaults.queryASTMaxResults
            let path = try file.map { file in try context.sessionPath(of: file) }
            let result = try await context.operating.queryAST(
                language: language,
                query: astQuery,
                options: QueryASTOptions(maxResults: path == nil ? most : CodeContextGraphResolver.allMatches)
            )
            guard path != nil else {
                return result
            }
            let kept = Self.matches(of: result, inFile: path)
            return QueryASTResult(
                matches: Array(kept.prefix(most)), filesScanned: result.filesScanned,
                truncated: result.truncated || kept.count > most)
        }
    }
}
