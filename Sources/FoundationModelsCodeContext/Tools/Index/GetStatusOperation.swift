import FoundationModels
import Operations

/// The `get status` operation, a field of the group `code`.
///
/// It gives the progress of the index of the workspace: the number of files
/// that the walk found, and the number of files that each layer indexed.
@Generable
@Operation(
    verb: "get",
    noun: "status",
    description: "Give the progress of the index of the workspace: the number of files that the walk found, and the number of files that each layer indexed.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetStatusOperation {}

extension GetStatusOperation {
    /// The engine call of the operation. The `status` query of the
    /// `codeContext` endpoint makes the same call, thus the field and the
    /// operation are one action.
    ///
    /// - Parameter operating: The operations of the workspace.
    /// - Returns: The progress of the index.
    static func run(on operating: any CodeContextOperating) async -> IndexProgress {
        await operating.indexStatus()
    }

    /// Calls `run(on:)`: `indexStatus()`.
    ///
    /// The operation has no parameters, because the engine call has none.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<IndexProgress> {
        try await ToolSupport.outcome {
            await Self.run(on: context.operating)
        }
    }
}
