import FoundationModelsExtras
import FoundationModelsMetadataRegistry
import Graphiti

/// The schema of the search and analysis queries of the `codeContext`
/// endpoint: the `CodeMatch`, `GrepMatch`, `Duplicate`, `AstMatch`,
/// `BlastRadius` and `BlastRadiusFile` types and their pages, and the root
/// fields `searchSymbols`, `searchCode`, `workspaceSymbols`, `grep`,
/// `findDuplicates`, `queryAst` and `blastRadius`.
enum CodeContextGraphSearchSchema {
    /// A field of the `Query` type of the endpoint.
    typealias QueryField = FieldComponent<CodeContextGraphResolver, CodeContextGraphContext>

    /// The description of the `path` field of a place in the code.
    private static let pathDescription = "The path of the file, relative to the session folder."

    /// The description of the `file` edge of a place in the code.
    static let fileDescription = "The file of the place."

    /// The description of the `symbol` edge of a place in the code.
    static let symbolDescription =
        "The narrowest symbol that holds the first line of the place, or null when no symbol holds it."

    /// The description of the `path` argument of a field that reads one
    /// file.
    private static let pathArgumentDescription =
        "The path of a file, relative to the session folder, or absolute in the session folder."

    /// The description of the `query` argument of `searchCode`.
    private static let codeQueryDescription = "The text to search for: words or a free-text description."

    /// The description of the `query` argument of a search of symbols.
    private static let symbolQueryDescription = "The text that the name of a symbol matches."

    /// The type of each item of the search and analysis queries, and the page
    /// type of each list of them.
    ///
    /// - Returns: The types.
    @TypeComponentBuilder<CodeContextGraphResolver, CodeContextGraphContext>
    static func types() -> [CodeContextGraphPaging.SchemaType] {
        Type(CodeContextGraphCodeMatch.self, as: "CodeMatch") {
            Field("path", at: \.path).description(pathDescription)
            Field("startLine", at: \.startLine).description("The first line of the chunk. The first line is 1.")
            Field("endLine", at: \.endLine).description("The last line of the chunk. The first line is 1.")
            Field("text", at: \.text).description("The source text of the chunk.")
            Field("file", at: CodeContextGraphCodeMatch.file).description(fileDescription)
            Field("symbol", at: CodeContextGraphCodeMatch.symbol).description(symbolDescription)
        }
        .description("One chunk of code. It has no score: its place in the list is its rank.")
        CodeContextGraphPaging.pageType(of: CodeContextGraphCodeMatch.self, named: "CodeMatch")
        Type(CodeContextGraphGrepMatch.self, as: "GrepMatch") {
            Field("path", at: \.path).description(pathDescription)
            Field("line", at: \.line).description("The line of the start of the match. The first line is 1.")
            Field("column", at: \.column)
                .description("The UTF-16 column of the start of the match. The first column is 1.")
            Field("text", at: \.text).description("The text of the line of the start of the match.")
            Field("file", at: CodeContextGraphGrepMatch.file).description(fileDescription)
            Field("symbol", at: CodeContextGraphGrepMatch.symbol).description(symbolDescription)
        }
        .description("The start of one match of a regular expression.")
        CodeContextGraphPaging.pageType(of: CodeContextGraphGrepMatch.self, named: "GrepMatch")
        Type(CodeContextGraphDuplicate.self, as: "Duplicate") {
            Field("similarity", at: \.similarity).description("The cosine similarity of the two chunks, from 0 to 1.")
            Field("a", at: \.a).description("The chunk that the search compared from.")
            Field("b", at: \.b).description("The near copy of a.")
        }
        .description("Two chunks of code that are near copies.")
        CodeContextGraphPaging.pageType(of: CodeContextGraphDuplicate.self, named: "Duplicate")
        Type(CodeContextGraphASTMatch.self, as: "AstMatch") {
            Field("path", at: \.path).description(pathDescription)
            Field("startLine", at: \.startLine).description("The line of the start of the match. The first line is 1.")
            Field("startColumn", at: \.startColumn)
                .description("The UTF-16 column of the start of the match. The first column is 1.")
            Field("endLine", at: \.endLine).description("The line of the end of the match. The first line is 1.")
            Field("endColumn", at: \.endColumn)
                .description("The UTF-16 column after the last character of the match. The first column is 1.")
            Field("captures", at: \.captures)
                .description(
                    "Each capture of the match, in the order of the query: an array of objects with name, kind, "
                        + "text, startLine, startColumn, endLine and endColumn. The first line and the first column "
                        + "are 1.")
            Field("text", at: \.text).description("The source text of the match.")
            Field("file", at: CodeContextGraphASTMatch.file).description(fileDescription)
            Field("symbol", at: CodeContextGraphASTMatch.symbol).description(symbolDescription)
        }
        .description("One match of a tree-sitter query, from the start of its first capture to the end of its last.")
        CodeContextGraphPaging.pageType(of: CodeContextGraphASTMatch.self, named: "AstMatch")
        Type(CodeContextGraphBlastRadiusFile.self, as: "BlastRadiusFile") {
            Field("path", at: \.path).description(pathDescription)
            Field("hops", at: \.hops)
                .description("The first hop of a call edge at which the walk reached the file. The first hop is 1.")
            Field("file", at: CodeContextGraphBlastRadiusFile.file).description("The file.")
            Field("symbol", at: \.symbol)
                .description(
                    "The first symbol of the file that the walk reached, or null when the outline of the file does "
                        + "not hold it.")
        }
        .description("One file that a change can affect.")
        Type(CodeContextGraphBlastRadius.self, as: "BlastRadius") {
            Field("files", at: \.files).description("Each file that the walk reached, at its first hop.")
            Field("symbols", at: \.symbols).description("Each symbol that the walk reached, one time.")
        }
        .description("The files and the symbols that a change can affect, through the callers of the changed symbols.")
    }

    /// The root fields of the search and analysis queries.
    ///
    /// - Returns: The fields.
    @FieldComponentBuilder<CodeContextGraphResolver, CodeContextGraphContext>
    static func queryFields() -> [QueryField] {
        Field(CodeContextGraphSearchSymbolsArguments.fieldName, at: CodeContextGraphResolver.searchSymbols) {
            Argument("query", at: \.query).description(SearchQuery.syntaxSummary)
            Argument(PageList.filterArgument, at: \.filter)
                .description(
                    "A filter in the one filter syntax, for example kind:function. The keys are name, "
                        + "qualifiedName, kind (function, method, type or other) and path.")
            Argument("kind", at: \.kind)
                .description("The one kind of symbol to keep. The same as the term kind:<kind> of the filter.")
            Argument("maxResults", at: \.maxResults)
                .description(
                    "The most matches of the whole list, over all the pages. Leave it out for each match. total "
                        + "counts the matches of the list.")
            CodeContextGraphPaging.firstArgument(\CodeContextGraphSearchSymbolsArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphSearchSymbolsArguments.after)
        }
        .description(
            "The symbols that the one search finds for the query, in its order, with no score, that pass the "
                + "filter. A word of the query finds a name that is the word, contains it, or is one edit from it. "
                + "A query with no plain word gives each symbol that passes. total counts the matches. Gives "
                + "INVALID_QUERY, INVALID_PAGE_SIZE or INVALID_CURSOR.")
        Field(CodeContextGraphResolver.searchCodeField, at: CodeContextGraphResolver.searchCode) {
            Argument("query", at: \.query).description(codeQueryDescription)
            Argument("topK", at: \.topK).defaultValue(CodeContextDefaults.searchTopK)
                .description("The number of chunks to rank, over all the pages.")
            CodeContextGraphPaging.firstArgument(\CodeContextGraphSearchCodeArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphSearchCodeArguments.after)
        }
        .description(
            "The chunks of code that are near the query, the best match first, from the ranking of the top topK "
                + "chunks of one search (\(CodeContextDefaults.searchTopK) by default), so total is null. Gives "
                + "INVALID_PAGE_SIZE or INVALID_CURSOR.")
        Field(CodeContextGraphResolver.workspaceSymbolsField, at: CodeContextGraphResolver.workspaceSymbols) {
            Argument("query", at: \.query).description(symbolQueryDescription)
            CodeContextGraphPaging.firstArgument(\CodeContextGraphQueryArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphQueryArguments.after)
        }
        .description(
            "The symbols that the language servers find for the query, empty when no server runs. Gives "
                + "INVALID_PAGE_SIZE or INVALID_CURSOR.")
        grepField()
        duplicatesField()
        queryASTField()
        blastRadiusField()
    }

    /// The root field `grep`.
    ///
    /// - Returns: The field.
    private static func grepField() -> QueryField {
        Field(CodeContextGraphGrepArguments.fieldName, at: CodeContextGraphResolver.grep) {
            Argument("pattern", at: \.pattern).description("The regular expression, in ICU syntax.")
            Argument("languages", at: \.languages)
                .description("The file extensions of the languages to search, with no dot, for example swift.")
            Argument("glob", at: \.glob).description("A glob that the path of a file must match, for example *.swift.")
            CodeContextGraphPaging.firstArgument(\CodeContextGraphGrepArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphGrepArguments.after)
        }
        .description(
            "The start of each match of a regular expression in the indexed code, by file. Gives INVALID_PATTERN, "
                + "INVALID_PAGE_SIZE or INVALID_CURSOR.")
    }

    /// The root field `findDuplicates`.
    ///
    /// - Returns: The field.
    private static func duplicatesField() -> QueryField {
        Field(CodeContextGraphDuplicatesArguments.fieldName, at: CodeContextGraphResolver.findDuplicates) {
            Argument("path", at: \.path)
                .description("\(pathArgumentDescription) Only the chunks of this file are compared from.")
            Argument("minSimilarity", at: \.minSimilarity)
                .defaultValue(CodeContextDefaults.duplicateMinSimilarity)
                .description("The lowest cosine similarity of a pair, from 0 to 1.")
            Argument("minChunkBytes", at: \.minChunkBytes).defaultValue(CodeContextDefaults.duplicateMinChunkBytes)
                .description("The smallest size, in bytes, of a chunk to compare.")
            Argument("maxPerChunk", at: \.maxPerChunk).defaultValue(CodeContextDefaults.duplicateMaxPerChunk)
                .description("The most near copies that the search keeps for one chunk.")
            CodeContextGraphPaging.firstArgument(\CodeContextGraphDuplicatesArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphDuplicatesArguments.after)
        }
        .description(
            "Each pair of chunks of code that are near copies, one time. The search keeps the best copies of each "
                + "chunk, so total is null. Gives INVALID_PATH, INVALID_PAGE_SIZE or INVALID_CURSOR.")
    }

    /// The root field `queryAst`.
    ///
    /// - Returns: The field.
    private static func queryASTField() -> QueryField {
        Field(CodeContextGraphQueryASTArguments.fieldName, at: CodeContextGraphResolver.queryAst) {
            Argument("language", at: \.language).description("The name of the language, for example swift.")
            Argument("query", at: \.query)
                .description("A tree-sitter S-expression query, for example (function_declaration) @function.")
            Argument("path", at: \.path).description("\(pathArgumentDescription) Only this file is queried.")
            CodeContextGraphPaging.firstArgument(\CodeContextGraphQueryASTArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphQueryASTArguments.after)
        }
        .description(
            "Each match of a tree-sitter query in the files of a language, with its captures. Gives "
                + "INVALID_AST_QUERY, INVALID_PATH, INVALID_PAGE_SIZE or INVALID_CURSOR.")
    }

    /// The root field `blastRadius`.
    ///
    /// - Returns: The field.
    private static func blastRadiusField() -> QueryField {
        Field("blastRadius", at: CodeContextGraphResolver.blastRadius) {
            Argument("paths", at: \.paths)
                .description(
                    "The files that change: paths relative to the session folder, or globs. Give paths or scope.")
            Argument("symbol", at: \.symbol)
                .description("The name of the symbol that changes, in the one path that is not a glob.")
            Argument("scope", at: \.scope)
                .description(
                    "The changes of the working tree (\(CodeContextGraphBlastRadiusArguments.workingScope)), or of a "
                        + "commit or a <from>..<to> range. Give paths or scope.")
            Argument("maxHops", at: \.maxHops).defaultValue(CodeContextDefaults.blastRadiusMaxHops)
                .description("The most hops of call edges from the changed symbols.")
        }
        .description(
            "The files and the symbols that a change can affect: the callers of the changed symbols, hop by hop. "
                + "Gives INVALID_TARGET or INVALID_PATH.")
    }
}
