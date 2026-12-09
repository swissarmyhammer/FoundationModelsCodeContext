import FoundationModels
import FoundationModelsExtras
import Operations

/// The `detect projects` operation of the `code_index` tool and of the `code`
/// tool.
///
/// It finds the marker file of each language in the workspace, for example
/// `Package.swift`, and gives one standard page of the projects, one project
/// for each language that it finds.
@Generable
@Operation(
    verb: "detect",
    noun: "projects",
    description: "Find the marker file of each language in the workspace, for example Package.swift, and give one project for each language.",
    isReadOnly: true,
    exposure: .both
)
internal struct DetectProjectsOperation {
    /// The most projects of the page, or `nil` for the default size.
    @Guide(description: ListPaging.limitText)
    @OperationParam(aliases: ["first"])
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: ListPaging.cursorText)
    @OperationParam(aliases: ["after"])
    var cursor: String?
}

extension DetectProjectsOperation {
    /// The identity of the list of the projects, for its cursors. The
    /// detection takes no argument, thus the list has no other part.
    private static let pageList = PageList(opString)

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

    /// Calls `run(on:)`: `detectProjects()`, and gives one page of the
    /// projects, in the order of the detection, with their count.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The page, or the shared code of a page that the call cannot
    ///   give.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<Page<DetectedProject>> {
        try await ToolSupport.outcome {
            try CodeContextGraphPaging.page(
                of: try await Self.run(on: context.operating), id: Self.pageID(of:), first: limit, after: cursor,
                list: Self.pageList)
        }
    }

    /// The id of a project in its list: its directory and its language. One
    /// directory can hold the projects of two languages.
    ///
    /// - Parameter project: The project.
    /// - Returns: The id.
    private static func pageID(of project: DetectedProject) -> String {
        "\(project.directory.path)#\(project.language)"
    }
}
