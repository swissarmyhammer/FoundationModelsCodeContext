import FoundationModels
import Operations

/// The `grep code` operation, a field of the group `code`.
///
/// It finds the indexed code chunks whose text matches a regular expression.
/// For each match, the answer is the innermost indexed symbol that holds the
/// start of the match, for example the method and not its class. Two symbols
/// on one line each give their own answer. The search does not wait for an
/// index pass. The `unindexedFiles` field of the answer tells when the index is
/// partial.
@Operation(
    verb: "grep",
    noun: "code",
    description: "Find the indexed code chunks whose text matches a regular expression. Each match is answered with the innermost indexed symbol that holds its start, for example the method and not its class. You can limit the search by language or by file glob. The search does not wait for the index. When unindexedFiles is more than zero, the index is partial and the answer can miss matches.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GrepCodeOperation {
    /// The regular expression to search for, in ICU syntax.
    @Guide(description: "The regular expression, in ICU syntax, to search for in the text of the indexed code chunks.")
    @OperationParam(aliases: ["regex", "query"])
    var pattern: String

    /// The languages to search, or `nil` for all the languages.
    @Guide(
        description:
            "The file extensions of the languages to search, with no dot, for example swift. If you give no extension, the operation searches all the languages."
    )
    @OperationParam(aliases: ["extensions", "langs"])
    var languages: [String]?

    /// The glob that a file path must match, or `nil` for all the files.
    @Guide(
        description:
            "A POSIX glob that the path of a file must match, for example `*.swift`, relative to the workspace root, or absolute in it. If you give no glob, the operation searches all the files."
    )
    @OperationParam(aliases: ["glob", "include"])
    var filePattern: String?

    /// The maximum number of results, or `nil` for the default.
    @Guide(description: ParameterGuide.maxResults)
    @OperationParam(aliases: ["limit", "max", "first"])
    var maxResults: Int?
}

extension GrepCodeOperation {
    /// Calls `grepCode(pattern:languages:filePattern:maxResults:)`. A
    /// `maxResults` below 1 gives `INVALID_PAGE_SIZE` before the engine call,
    /// and a glob is read as the endpoint reads each path
    /// (`CodeContextToolContext.sessionPath(of:)`): a glob that is not in the
    /// session folder gives `INVALID_PATH`.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<GrepCodeResult> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.requireCount(maxResults)
            return try await context.operating.grepCode(
                pattern: pattern,
                languages: languages ?? CodeContextDefaults.grepLanguages,
                filePattern: try filePattern.map { glob in try context.sessionPath(of: glob) },
                maxResults: maxResults ?? CodeContextDefaults.maxQueryResults
            )
        }
    }
}

extension GrepCodeOperation: Generable {
    /// The schema of the operation, from its parameter metadata.
    static var generationSchema: GenerationSchema {
        ToolListParameter.schema(of: Self.self)
    }

    /// The payload that decodes to this operation.
    var generatedContent: GeneratedContent {
        ToolListParameter.content(of: [
            ("pattern", pattern), ("languages", languages), ("filePattern", filePattern), ("maxResults", maxResults),
        ])
    }

    /// Decodes the operation. `languages` is a text or a list of texts, as a
    /// GraphQL list argument takes one value, so each tool that hosts the
    /// operation takes a bare text.
    ///
    /// - Parameter content: The payload of the call.
    /// - Throws: An error when a parameter has a value of the wrong type.
    init(_ content: GeneratedContent) throws {
        self.init(
            pattern: try content.value(String.self, forProperty: "pattern"),
            languages: try ToolListParameter.strings(in: content, forProperty: "languages"),
            filePattern: try content.value(String?.self, forProperty: "filePattern"),
            maxResults: try content.value(Int?.self, forProperty: "maxResults"))
    }
}
