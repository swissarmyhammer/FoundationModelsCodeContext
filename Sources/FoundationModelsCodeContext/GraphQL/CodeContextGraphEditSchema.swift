import FoundationModelsExtras
import Graphiti

/// The schema of the types of the fields of the `codeContext` endpoint that a
/// live language server answers: the `CodeDiagnosticSeverity` enum and the
/// `CodeDiagnostic`, `CodeAction` and `FileEdit` types.
/// `CodeFile.diagnostics`, `Position.codeActions` and `Position.renameEdits`
/// give them.
enum CodeContextGraphEditSchema {
    /// The description of the `file` edge of a diagnostic or an edit: the
    /// one of each place in the code.
    private static let fileDescription = CodeContextGraphSearchSchema.fileDescription

    /// The description of the `symbol` edge of a diagnostic or an edit: the
    /// one of each place in the code.
    private static let symbolDescription = CodeContextGraphSearchSchema.symbolDescription

    /// The enum and the types of the fields that a live language server
    /// answers.
    ///
    /// - Returns: The types.
    @TypeComponentBuilder<CodeContextGraphResolver, CodeContextGraphContext>
    static func types() -> [CodeContextGraphPaging.SchemaType] {
        Enum(CodeContextGraphDiagnosticSeverity.self, as: "CodeDiagnosticSeverity") {
            Value(.error).description("An error.")
            Value(.warning).description("A warning.")
            Value(.information).description("An information.")
            Value(.hint).description("A hint.")
        }
        .description("The severity of a diagnostic.")
        Type(CodeContextGraphDiagnostic.self, as: "CodeDiagnostic") {
            Field("path", at: \.path).description("The path of the file, relative to the session folder.")
            Field("line", at: \.line).description("The line of the start of the diagnostic. The first line is 1.")
            Field("column", at: \.column)
                .description("The UTF-16 column of the start of the diagnostic. The first column is 1.")
            Field("endLine", at: \.endLine).description("The line of the end of the diagnostic. The first line is 1.")
            Field("endColumn", at: \.endColumn)
                .description("The UTF-16 column after the last character of the diagnostic. The first column is 1.")
            Field("severity", at: \.severity).description("The severity of the diagnostic.")
            Field("message", at: \.message).description("The message of the diagnostic.")
            Field("source", at: \.source)
                .description("The tool that reports the diagnostic, for example rustc, or null.")
            Field("code", at: \.code).description("The code of the diagnostic, for example E0308, or null.")
            Field("file", at: CodeContextGraphDiagnostic.file).description(fileDescription)
            Field("symbol", at: CodeContextGraphDiagnostic.symbol).description(symbolDescription)
        }
        .description("One error, warning, information or hint that a language server reports on a range of a file.")
        Type(CodeContextGraphFileEdit.self, as: "FileEdit") {
            Field("path", at: \.path)
                .description(
                    "The path of the file, relative to the session folder, or absolute when the file is not in "
                        + "the folder.")
            Field("startLine", at: \.startLine).description("The line of the start of the range. The first line is 1.")
            Field("startColumn", at: \.startColumn)
                .description("The UTF-16 column of the start of the range. The first column is 1.")
            Field("endLine", at: \.endLine).description("The line of the end of the range. The first line is 1.")
            Field("endColumn", at: \.endColumn)
                .description("The UTF-16 column after the last character of the range. The first column is 1.")
            Field("newText", at: \.newText).description("The text that replaces the range.")
            Field("file", at: CodeContextGraphFileEdit.file).description(fileDescription)
            Field("symbol", at: CodeContextGraphFileEdit.symbol).description(symbolDescription)
        }
        .description("One replacement of the text of a range of a file. The endpoint gives it and writes nothing.")
        Type(CodeContextGraphCodeAction.self, as: "CodeAction") {
            Field("title", at: \.title).description("The title of the action.")
            Field("kind", at: \.kind).description("The kind of the action, for example quickfix, or null.")
            Field("isPreferred", at: \.isPreferred).description("Whether the language server prefers the action.")
            Field("edits", at: \.edits)
                .description("Each edit of the action, empty for an action that only runs a command of the server.")
        }
        .description("One code action of a range, for example a quick fix or a refactor.")
    }
}
