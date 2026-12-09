// The resolvers of the fields of the code graph of the `codeContext`
// endpoint that a live language server answers: `CodeFile.diagnostics`,
// `Position.codeActions` and `Position.renameEdits`. Each one makes the engine
// call of its tool operation (`get diagnostics`, `get code_actions` and
// `get rename_edits`) with the defaults of that operation.

extension CodeContextGraphResolver {
    /// Whether `CodeFile.diagnostics` also gives the diagnostics of the files
    /// that depend on the file: no, because the field gives the diagnostics
    /// of its own file.
    static let fileDiagnosticsIncludeDependents = false

    /// Gives the diagnostics of a file, from the lowest severity that the
    /// tool operation `get diagnostics` reports by default.
    ///
    /// The wait for the reports to settle, and the most diagnostics of one
    /// report, are the defaults of the operation (`CodeContextDefaults`).
    ///
    /// - Parameter path: The path of the file, relative to the session
    ///   folder.
    /// - Returns: Each diagnostic of the file, in the order of the report.
    /// - Throws: The error of the operation.
    func diagnostics(ofFile path: String) async throws -> [CodeContextGraphDiagnostic] {
        let report = try await operating.diagnostics(
            scope: .file(path),
            severity: CodeContextDefaults.diagnosticsSeverity,
            includeDependents: Self.fileDiagnosticsIncludeDependents,
            settleWindow: CodeContextDefaults.diagnosticsSettleWindow,
            hardTimeout: CodeContextDefaults.diagnosticsHardTimeout,
            perReportCap: CodeContextDefaults.diagnosticsPerReportCap)
        return report.records.map { record in CodeContextGraphDiagnostic(record, resolver: self) }
    }

    /// Gives the code actions of the range from a position to an end, of
    /// each kind.
    ///
    /// - Parameters:
    ///   - position: The position of the start of the range.
    ///   - arguments: The 1-based end of the range. A part that the call
    ///     leaves out is the part of the position.
    /// - Returns: Each code action, in the order of the server, empty when no
    ///   live server answers.
    /// - Throws: `CodeContextGraphError.invalidPosition` for an end line or
    ///   an end column less than 1, and the error of the operation.
    func codeActions(
        from position: CodeContextGraphPositionNode, arguments: CodeContextGraphCodeActionsArguments
    ) async throws -> [CodeContextGraphCodeAction] {
        let endLine = arguments.endLine ?? position.line
        let endColumn = arguments.endColumn ?? position.column
        try Self.checkPosition(line: endLine, column: endColumn)
        let result = try await operating.codeActions(
            filePath: position.path, startLine: position.position.line, startCharacter: position.position.character,
            endLine: ToolCoordinates.zeroBased(line: endLine), endCharacter: ToolCoordinates.zeroBased(column: endColumn),
            diagnostics: [], only: nil)
        return result.actions.map { action in
            CodeContextGraphCodeAction(
                title: action.title, kind: action.kind, isPreferred: action.isPreferred ?? false,
                edits: fileEdits(of: action.edit))
        }
    }

    /// Gives the edits of a rename of the symbol at a position. It writes no
    /// file.
    ///
    /// - Parameters:
    ///   - position: The position in the coordinates of the engine.
    ///   - newName: The new name of the symbol.
    /// - Returns: Each edit of the rename, file by file, empty when the
    ///   symbol cannot be renamed or no live server answers.
    /// - Throws: The error of the operation.
    func renameEdits(
        at position: CodeContextGraphPosition, newName: String
    ) async throws -> [CodeContextGraphFileEdit] {
        let result = try await operating.renameEdits(
            filePath: position.path, line: position.line, character: position.character, newName: newName)
        return fileEdits(of: result.edit)
    }

    /// Gives the edits of a workspace edit of a language server.
    ///
    /// - Parameter edit: The workspace edit, or `nil` for no edit.
    /// - Returns: The edits, by the URI of their file and then in the order of
    ///   the server. The path of each edit is relative to the session folder,
    ///   or absolute when the file is not in the folder.
    func fileEdits(of edit: WorkspaceEdit?) -> [CodeContextGraphFileEdit] {
        (edit?.changes ?? [:]).sorted { first, second in first.key < second.key }.flatMap { uri, edits in
            let path = root.relativeFilePath(fromURI: DocumentURI(uri))
            return edits.map { edit in CodeContextGraphFileEdit(path: path, edit: edit, resolver: self) }
        }
    }
}
