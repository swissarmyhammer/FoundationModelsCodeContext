import Foundation

/// The shared context of each FoundationModels tool operation of this package.
///
/// Each tool operates on one `CodeContext`. `OperationTool` gives this value
/// to each operation of the tool when the operation executes.
///
/// The type is internal because no public API takes it or returns it: the
/// public tool factory returns `[any Tool]`.
internal struct CodeContextToolContext: Sendable {
    /// The `CodeContext` that the operations call.
    let operating: any CodeContextOperating

    /// The session folder, which reads each path that a model sends.
    let root: WorkspaceRoot

    /// Makes the context of one `CodeContext`. The session folder is the
    /// root directory of `operating`.
    ///
    /// - Parameter operating: The `CodeContext` that the operations call.
    init(operating: any CodeContextOperating) {
        self.operating = operating
        root = WorkspaceRoot(operating.rootDirectory)
    }

    /// Reads a path that a model sent, as the `codeContext` endpoint reads it
    /// (`WorkspaceRoot.sessionPath(of:)`).
    ///
    /// - Parameter path: The path that the call sent: relative to the session
    ///   folder, or absolute in it.
    /// - Returns: The path relative to the session folder.
    /// - Throws: `CodeContextGraphError.invalidPath`; `ToolSupport.outcome(of:)`
    ///   gives it as a coded answer.
    func sessionPath(of path: String) throws(CodeContextGraphError) -> String {
        try root.sessionPath(of: path)
    }
}
