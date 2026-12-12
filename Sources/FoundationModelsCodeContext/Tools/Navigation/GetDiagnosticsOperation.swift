import FoundationModels
import Operations

/// The `get diagnostics` operation, a field of the group `code`.
///
/// It gives the errors and the warnings of a scope: the working tree, one file
/// or a glob, or the files that a commit changed.
@Generable
@Operation(
    verb: "get",
    noun: "diagnostics",
    description: "Give the errors and the warnings of a scope: the working tree, one file or a glob, or the files that a commit changed.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetDiagnosticsOperation {
    /// The name of the scope to diagnose.
    @Guide(
        description:
            "The scope to diagnose: working (each file that the working tree changes), file (the file or the glob of `file`), or sha (the files that the commit of `sha` changes).",
        .anyOf(["working", "file", "sha"])
    )
    @OperationParam(aliases: ["mode"])
    var scope: String

    /// The file of the scope `file`, or `nil` for each other scope.
    @Guide(description: ParameterGuide.navigationFile)
    @OperationParam(aliases: ["path", "filePath", "filename"])
    var file: String?

    /// The commit of the scope `sha`, or `nil` for each other scope.
    @Guide(description: ParameterGuide.sha)
    @OperationParam(aliases: ["ref", "commit", "revision", "range"])
    var sha: String?

    /// The lowest severity to report, or `nil` for the default.
    @Guide(
        description: "The lowest severity to report: error, warning, information or hint.",
        .anyOf(["error", "warning", "information", "hint"])
    )
    @OperationParam(aliases: ["level", "minSeverity"])
    var severity: String?
}

extension GetDiagnosticsOperation {
    /// The allowed names of `severity`, and the severity of each name.
    private static let severityChoices: [(name: String, value: DiagnosticSeverity)] = [
        (name: "error", value: .error),
        (name: "warning", value: .warning),
        (name: "information", value: .information),
        (name: "hint", value: .hint),
    ]

    /// Calls `diagnostics(scope:severity:includeDependents:settleWindow:hardTimeout:perReportCap:)`.
    ///
    /// The operation parses `scope` and `severity`. A name that no table holds,
    /// and a scope with no `file` or no `sha`, give a corrective message, and
    /// the engine call does not run. A file that is not in the session folder
    /// gives `INVALID_PATH`.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<DiagnosticsReport> {
        switch parsedScope() {
        case .corrective(let message):
            return .corrective(message)
        case .value(let reportScope):
            let parse = ToolSupport.parseOptionalChoice(severity, choices: Self.severityChoices, parameter: "severity")
            return try await ToolSupport.outcome(after: parse) { lowestSeverity in
                try await context.operating.diagnostics(
                    scope: try Self.confined(reportScope, in: context),
                    severity: lowestSeverity ?? CodeContextDefaults.diagnosticsSeverity,
                    includeDependents: CodeContextDefaults.diagnosticsIncludeDependents,
                    settleWindow: CodeContextDefaults.diagnosticsSettleWindow,
                    hardTimeout: CodeContextDefaults.diagnosticsHardTimeout,
                    perReportCap: CodeContextDefaults.diagnosticsPerReportCap
                )
            }
        }
    }

    /// Reads the file of a scope `file` as the endpoint reads the path of a
    /// file (`CodeContextToolContext.sessionPath(of:)`); another scope has no
    /// path.
    ///
    /// - Parameters:
    ///   - scope: The scope of the call.
    ///   - context: The tool context.
    /// - Returns: `scope`, with a file path relative to the session folder.
    /// - Throws: `CodeContextGraphError.invalidPath` for a file that is not in
    ///   the session folder.
    private static func confined(
        _ scope: DiagnosticsScope, in context: CodeContextToolContext
    ) throws(CodeContextGraphError) -> DiagnosticsScope {
        guard case .file(let path) = scope else {
            return scope
        }
        return .file(try context.sessionPath(of: path))
    }

    /// Parses `scope` and makes the scope of the engine call.
    ///
    /// - Returns: `.value(_:)` with the scope, or `.corrective(_:)` when the
    ///   name of the scope is not valid, or when the scope has no file and no
    ///   commit.
    private func parsedScope() -> ChoiceParse<DiagnosticsScope> {
        switch ToolSupport.parseChoice(scope, choices: ToolScopeKind.choices, parameter: "scope") {
        case .corrective(let message):
            return .corrective(message)
        case .value(let kind):
            return reportScope(of: kind)
        }
    }

    /// Makes the scope of the engine call from a scope kind.
    ///
    /// The kinds `working` and `sha` use the shared scope of
    /// `ToolScopeKind.scope(sha:)`. The kind `file` reads `file` here.
    ///
    /// - Parameter kind: The scope kind that `scope` selects.
    /// - Returns: `.value(_:)` with the scope, or `.corrective(_:)` when the
    ///   scope kind needs a parameter that the model did not give.
    private func reportScope(of kind: ToolScopeKind) -> ChoiceParse<DiagnosticsScope> {
        if let shared = kind.scope(sha: sha) {
            return shared
        }
        guard let file else {
            return .corrective(ToolScopeKind.missingFileMessage)
        }
        return .value(.file(file))
    }
}
