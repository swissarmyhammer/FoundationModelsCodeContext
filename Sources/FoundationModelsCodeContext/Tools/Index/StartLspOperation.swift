import FoundationModels
import Operations

/// The `start lsp` operation, a field of the group `code`.
///
/// It starts the language servers of the workspace again after `stop lsp`.
@Generable
@Operation(
    verb: "start",
    noun: "lsp",
    description: "Start the language servers of the workspace again after `stop lsp`. The workspace detects its projects again and installs a missing server when the auto install is on.",
    // The auto install of a missing server runs a package manager (brew, npm, pipx, go install): network.
    facts: [.change, .network],
    exposure: .graphQL
)
internal struct StartLspOperation {}

extension StartLspOperation {
    /// The engine call of the operation. The `startLanguageServers` mutation
    /// of the `codeContext` endpoint makes the same call, thus the field and
    /// the operation are one action.
    ///
    /// - Parameter operating: The operations of the workspace.
    /// - Returns: The statuses of the servers after the start.
    /// - Throws: The project detection error of the start.
    static func run(on operating: any CodeContextOperating) async throws -> [ServerStatus] {
        try await operating.startLanguageServers()
    }

    /// Calls `run(on:)`: `startLanguageServers()`.
    ///
    /// The operation has no parameters, because the engine call has none.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<[ServerStatus]> {
        try await ToolSupport.outcome {
            try await Self.run(on: context.operating)
        }
    }
}
