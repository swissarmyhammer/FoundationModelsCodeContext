import FoundationModels
import Operations

/// The `stop lsp` operation, a field of the group `code`.
///
/// It stops each language server of the workspace, so that the server
/// releases its file locks. The index continues to answer.
@Generable
@Operation(
    verb: "stop",
    noun: "lsp",
    description: "Stop each language server of the workspace, so that it releases its file locks, for example before a build cleanup. The index continues to answer. Use `start lsp` to start the servers again.",
    facts: [.change],
    exposure: .graphQL
)
internal struct StopLspOperation {}

extension StopLspOperation {
    /// The engine call of the operation. The `stopLanguageServers` mutation
    /// of the `codeContext` endpoint makes the same call, thus the field and
    /// the operation are one action.
    ///
    /// - Parameter operating: The operations of the workspace.
    /// - Returns: The statuses of the servers after the stop.
    static func run(on operating: any CodeContextOperating) async -> [ServerStatus] {
        await operating.stopLanguageServers()
    }

    /// Calls `run(on:)`: `stopLanguageServers()`.
    ///
    /// The operation has no parameters, because the engine call has none.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<[ServerStatus]> {
        try await ToolSupport.outcome {
            await Self.run(on: context.operating)
        }
    }
}
