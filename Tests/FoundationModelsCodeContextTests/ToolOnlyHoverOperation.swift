import FoundationModels
import Operations

@testable import FoundationModelsCodeContext

/// The operation `get hover` with the exposure `.tool`: a model sees it, and
/// the GraphQL group does not have it, so its field gets no mark.
@Generable
@Operation(
    verb: "get",
    noun: "hover",
    description: "Give the hover of a file, for a model only.",
    isReadOnly: true,
    exposure: .tool
)
struct ToolOnlyHoverOperation {
    /// The file of the hover.
    @Guide(description: "A file path relative to the workspace root.")
    var file: String
}

extension ToolOnlyHoverOperation {
    /// Gives the file back: the test reads only the declaration.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The file.
    func execute(in context: CodeContextToolContext) async throws -> String {
        file
    }
}
