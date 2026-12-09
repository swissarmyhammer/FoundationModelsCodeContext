import FoundationModels
import Operations

/// The `detect projects` operation of the `code_index` tool.
///
/// It finds the marker file of each language in the workspace, for example
/// `Package.swift`, and gives one project for each language that it finds.
@Generable
@Operation(
    verb: "detect",
    noun: "projects",
    description: "Find the marker file of each language in the workspace, for example Package.swift, and give one project for each language.",
    isReadOnly: true,
    exposure: .both
)
internal struct DetectProjectsOperation {}

extension DetectProjectsOperation {
    /// The engine call of the operation. The `projects` query of the
    /// `codeContext` endpoint makes the same call, thus the field and the
    /// operation are one action.
    ///
    /// - Parameter operating: The operations of the workspace.
    /// - Returns: The projects of the workspace.
    /// - Throws: The error of the walk of the file tree.
    static func run(on operating: any CodeContextOperating) async throws -> [DetectedProject] {
        try await operating.detectProjects()
    }

    /// Calls `run(on:)`: `detectProjects()`.
    ///
    /// The operation has no parameters, because the engine call has none.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<[DetectedProject]> {
        try await ToolSupport.outcome {
            try await Self.run(on: context.operating)
        }
    }
}
