// The object types and the arguments of the fields of the `codeContext`
// endpoint that a live language server answers: `CodeFile.diagnostics`,
// `Position.codeActions` and `Position.renameEdits`.

// MARK: - Enums

/// The severity of a diagnostic, as the `codeContext` endpoint names it.
enum CodeContextGraphDiagnosticSeverity: String, Codable, CaseIterable, Sendable {
    /// An error.
    case error = "ERROR"

    /// A warning.
    case warning = "WARNING"

    /// An information.
    case information = "INFORMATION"

    /// A hint.
    case hint = "HINT"

    /// The severity of the engine.
    var engineSeverity: DiagnosticSeverity {
        switch self {
        case .error: .error
        case .warning: .warning
        case .information: .information
        case .hint: .hint
        }
    }

    /// Gives the GraphQL name of the severity of a diagnostic of the engine.
    ///
    /// - Parameter severity: The severity of the engine.
    init(_ severity: DiagnosticSeverity) {
        switch severity {
        case .error:
            self = .error
        case .warning:
            self = .warning
        case .information:
            self = .information
        case .hint:
            self = .hint
        }
    }
}

// MARK: - Object types

/// A range of a file with 1-based lines and 1-based UTF-16 columns: the one
/// conversion of a 0-based range of the engine for `CodeDiagnostic` and
/// `FileEdit`.
struct CodeContextGraphRange: Sendable {
    /// The 1-based line of the start of the range.
    let startLine: Int

    /// The 1-based UTF-16 column of the start of the range.
    let startColumn: Int

    /// The 1-based line of the end of the range.
    let endLine: Int

    /// The 1-based UTF-16 column of the end of the range: the column after
    /// its last character.
    let endColumn: Int

    /// Converts a 0-based range of the engine.
    ///
    /// - Parameter range: The 0-based range.
    init(_ range: LSPRange) {
        startLine = ToolCoordinates.oneBased(line: range.start.line)
        startColumn = ToolCoordinates.oneBased(column: range.start.character)
        endLine = ToolCoordinates.oneBased(line: range.end.line)
        endColumn = ToolCoordinates.oneBased(column: range.end.character)
    }
}

/// The `CodeDiagnostic` object: one error, warning, information or hint that a
/// language server reports on a range of a file, with the edges to its file
/// and to the symbol that holds it.
struct CodeContextGraphDiagnostic: CodeContextGraphPlace {
    /// The path of the file, relative to the session folder.
    let path: String

    /// The 1-based range of the diagnostic.
    let range: CodeContextGraphRange

    /// The severity of the diagnostic.
    let severity: CodeContextGraphDiagnosticSeverity

    /// The message of the diagnostic.
    let message: String

    /// The tool that reports the diagnostic, for example `rustc`, or `nil`.
    let source: String?

    /// The code of the diagnostic, for example `E0308`, or `nil`.
    let code: String?

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// The 1-based line of the start of the diagnostic.
    var line: Int {
        range.startLine
    }

    /// The 1-based UTF-16 column of the start of the diagnostic.
    var column: Int {
        range.startColumn
    }

    /// The 1-based line of the end of the diagnostic.
    var endLine: Int {
        range.endLine
    }

    /// The 1-based UTF-16 column after the last character of the diagnostic.
    var endColumn: Int {
        range.endColumn
    }

    /// The 1-based line that the `symbol` edge looks up.
    var anchorLine: Int {
        line
    }

    /// Makes the object of one diagnostic of a report.
    ///
    /// - Parameters:
    ///   - record: The diagnostic, with a 0-based range.
    ///   - resolver: The resolver of the edges.
    init(_ record: DiagnosticRecord, resolver: CodeContextGraphResolver) {
        path = record.path
        range = CodeContextGraphRange(record.range)
        severity = CodeContextGraphDiagnosticSeverity(record.severity)
        message = record.message
        source = record.source
        code = record.code
        self.resolver = resolver
    }
}

/// The `FileEdit` object: one replacement of the text of a range of a file,
/// with the edges to its file and to the symbol that holds it. The endpoint
/// gives an edit and writes nothing.
struct CodeContextGraphFileEdit: CodeContextGraphPlace {
    /// The path of the file, relative to the session folder, or absolute when
    /// the file is not in the folder.
    let path: String

    /// The 1-based range that the edit replaces.
    let range: CodeContextGraphRange

    /// The text that replaces the range.
    let newText: String

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// The 1-based line of the start of the range.
    var startLine: Int {
        range.startLine
    }

    /// The 1-based UTF-16 column of the start of the range.
    var startColumn: Int {
        range.startColumn
    }

    /// The 1-based line of the end of the range.
    var endLine: Int {
        range.endLine
    }

    /// The 1-based UTF-16 column after the last character of the range.
    var endColumn: Int {
        range.endColumn
    }

    /// The 1-based line that the `symbol` edge looks up.
    var anchorLine: Int {
        startLine
    }

    /// Makes the object of one edit of a language server.
    ///
    /// - Parameters:
    ///   - path: The path of the file of the edit.
    ///   - edit: The edit, with a 0-based range.
    ///   - resolver: The resolver of the edges.
    init(path: String, edit: TextEdit, resolver: CodeContextGraphResolver) {
        self.path = path
        range = CodeContextGraphRange(edit.range)
        newText = edit.newText
        self.resolver = resolver
    }
}

/// The `CodeAction` object: one code action of a range, for example a quick
/// fix or a refactor, with the edits that it makes.
struct CodeContextGraphCodeAction: Sendable {
    /// The title of the action.
    let title: String

    /// The kind of the action, for example `quickfix`, or `nil`.
    let kind: String?

    /// Whether the language server prefers the action. A server that does not
    /// say prefers no action.
    let isPreferred: Bool

    /// Each edit of the action, file by file. An action that only runs a
    /// command of the server has no edit.
    let edits: [CodeContextGraphFileEdit]
}

// MARK: - Arguments

/// The arguments of `CodeFile.diagnostics`.
struct CodeContextGraphDiagnosticsArguments: Codable, Sendable {
    /// The lowest severity to report, or `nil` for the lowest severity that
    /// the tool operation `get diagnostics` reports by default.
    let severity: CodeContextGraphDiagnosticSeverity?
}

/// The arguments of `Position.codeActions`.
struct CodeContextGraphCodeActionsArguments: Codable, Sendable {
    /// The 1-based line of the end of the range, or `nil` for the line of the
    /// position.
    let endLine: Int?

    /// The 1-based UTF-16 column of the end of the range, or `nil` for the
    /// column of the position.
    let endColumn: Int?

    /// The kinds of code action to keep, for example `quickfix` or
    /// `refactor`, or `nil` for each kind.
    let only: [String]?
}

/// The arguments of `Position.renameEdits`.
struct CodeContextGraphRenameEditsArguments: Codable, Sendable {
    /// The new name of the symbol at the position.
    let newName: String
}
