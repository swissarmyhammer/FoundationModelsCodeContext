import FoundationModels
import Operations

/// The `get lsp_status` operation, a field of the group `code`.
///
/// It gives the state of each language server that the workspace manages.
@Generable
@Operation(
    verb: "get",
    noun: "lsp_status",
    description: "Give the state of each language server that the workspace manages.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetLspStatusOperation {}

extension GetLspStatusOperation {
    /// The engine call of the operation. The `languageServers` query of the
    /// `codeContext` endpoint makes the same call, thus the field and the
    /// operation are one action.
    ///
    /// - Parameter operating: The operations of the workspace.
    /// - Returns: The status of each managed server.
    static func run(on operating: any CodeContextOperating) async -> [ServerStatus] {
        await operating.lspStatus()
    }

    /// Calls `run(on:)`: `lspStatus()`.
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
