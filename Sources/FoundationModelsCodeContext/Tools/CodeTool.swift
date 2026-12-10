import FoundationModels
import FoundationModelsExtras
import Operations

/// The `code` noun tool: the operations of the noun `code` that a model calls
/// directly. Each other operation of the noun is a field of the GraphQL group
/// `code` (Extras `docs/SHARED-SURFACES.md`, "How a tool is offered to a
/// model").
///
/// The tool fuses three operations of the package: `search code`,
/// `search symbols` and `detect projects`. Each one gives one standard page (`limit` and `cursor`,
/// with `first` and `after` as aliases) and the shared codes of a page. A
/// model selects an operation with `op`, in its model form
/// (`ModelOperationName`): `search` for `search code`, because `code` is the
/// noun of the tool, and `search symbols` and `detect projects`. The declared
/// names, the snippet names and the singular `search symbol` resolve too.
///
/// ``CodeContextTools/make(context:graph:includesSchemaInInstructions:)``
/// gives the tool with the group `code` of the host's endpoint. A host that mounts the tool under
/// ``name``, for example with Multitool's `withOperationTool(noun:tool:)`,
/// makes it with ``make(context:includesSchemaInInstructions:)``, which gives
/// no group.
///
/// ```swift
/// let code = try CodeTool.make(context: codeContext)
/// builder.withOperationTool(noun: CodeTool.name, tool: code)
/// ```
public enum CodeTool {
    /// The model-facing name of the tool, which is its noun.
    public static let name = "code"

    /// The declared op string of each operation of the tool, in the order of
    /// the fused schema. The list comes from the operations of the tool, so
    /// it cannot move away from them.
    public static let operationNames: [String] = operations().map(\.opString)

    /// The model-facing description of the tool.
    static let description =
        "Search the code of the workspace: `search` finds the code chunks that are near a free-text query, "
        + "`search symbols` finds the symbols whose name is near a query, and `detect projects` finds the language "
        + "of each project of the workspace. Each operation gives one page. To get the next page, give the "
        + "nextCursor of the page as `cursor`."

    /// The verb aliases of the tool, from the alias to the real verb.
    ///
    /// No key is a real verb of the tool: the resolver applies an alias before
    /// it compares, so such a key would send a real operation to a different
    /// operation.
    static let verbAliases: [String: String] = [
        "find": "search",
        "scan": "detect",
        "discover": "detect",
    ]

    /// The noun aliases of the tool, from the alias to the real noun.
    ///
    /// No key is a real noun of the tool, for the same reason as
    /// `verbAliases`. `symbol` and `project` are not keys: the resolver gives
    /// the singular and the plural of each noun, so `search symbol` runs
    /// `search symbols`.
    static let nounAliases: [String: String] = [
        "source": "code",
        "languages": "projects",
    ]

    /// Gives the operations of the tool, in the order of the fused schema.
    ///
    /// The fused schema keeps the first description of a shared parameter
    /// name. Each shared name (`query`, `limit` and `cursor`) has the same
    /// description in each operation.
    ///
    /// - Returns: The type-erased operations.
    static func operations() -> [AnyOperation<CodeContextToolContext>] {
        [
            AnyOperation(SearchCodeOperation.self),
            AnyOperation(SearchSymbolsOperation.self),
            AnyOperation(DetectProjectsOperation.self),
        ]
    }

    /// Makes the `code` tool for one tool context.
    ///
    /// - Parameters:
    ///   - context: The tool context that each operation receives.
    ///   - includesSchemaInInstructions: Whether FoundationModels adds the
    ///     schema of the tool to the prompt.
    /// - Returns: The fused tool, with the alias tables of the tool in its
    ///   resolver.
    /// - Throws: `SchemaFusionError` or `GenerationSchema.SchemaError` when the
    ///   schema fusion fails.
    static func make(
        context: CodeContextToolContext,
        includesSchemaInInstructions: Bool = CodeContextDefaults.includesSchemaInInstructions
    ) throws -> OperationTool<CodeContextToolContext> {
        try ToolSupport.makeOperationTool(
            name: name,
            description: description,
            verbAliases: verbAliases,
            nounAliases: nounAliases,
            operations: operations(),
            context: context,
            includesSchemaInInstructions: includesSchemaInInstructions
        )
    }

    /// Makes the `code` tool of one `CodeContext`, for a host to mount.
    ///
    /// The tool is an `OperationDescribing`, so the host can list its
    /// operations, find the operation of a model call with
    /// `operationDescriptor(for:)`, and dispatch one operation with
    /// `perform(_:)`.
    ///
    /// - Parameters:
    ///   - context: The `CodeContext` that each operation calls.
    ///   - includesSchemaInInstructions: Whether FoundationModels adds the
    ///     schema of the tool to the prompt.
    /// - Returns: The `code` tool.
    /// - Throws: `SchemaFusionError` or `GenerationSchema.SchemaError` when the
    ///   schema fusion fails.
    public static func make<Connection: LanguageServerConnection>(
        context: CodeContext<Connection>,
        includesSchemaInInstructions: Bool = CodeContextDefaults.includesSchemaInInstructions
    ) throws -> any OperationDescribing {
        try make(
            context: CodeContextToolContext(operating: context),
            includesSchemaInInstructions: includesSchemaInInstructions)
    }
}
