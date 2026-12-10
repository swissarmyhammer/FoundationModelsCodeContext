import FoundationModels
import Operations

/// The FoundationModels tool of this package.
///
/// This is the one way in for a host: `make(context:graph:includesSchemaInInstructions:)`
/// gives the `code` noun tool of one `CodeContext`, and the host gives it to a
/// `LanguageModelSession`. The host gives the one `codeContext` endpoint of
/// the session (``CodeContextGraph``), so the group `code` of the tool is
/// that endpoint and no second one. The tool types and the operation types
/// stay internal, so the host needs no `import Operations`.
///
/// ```swift
/// let graph = try CodeContextGraph(context: codeContext)
/// let tools = try CodeContextTools.make(context: codeContext, graph: graph)
/// let session = LanguageModelSession(tools: tools, instructions: instructions)
/// ```
public enum CodeContextTools {
    /// The name of the one tool of `make(context:graph:includesSchemaInInstructions:)`.
    public static let toolNames: [String] = [CodeTool.name]

    /// The op strings of the tool, with the name of the tool as the key.
    ///
    /// The list has the op strings of the tool, in the order of its fused
    /// schema. It comes from the operations of the tool, so it cannot move
    /// away from them. Code outside this module can thus list the operations
    /// without an `import Operations`.
    public static let operationNames: [String: [String]] = [
        CodeTool.name: CodeTool.operationNames
    ]

    /// Makes the tool of one `CodeContext`: the `code` noun tool
    /// (``CodeTool``), with `search code`, `search symbols` and
    /// `detect projects`.
    ///
    /// The tool also gives the group `code` of the unified GraphQL namespace
    /// (`GraphQLCatalogGroupProviding`): the group of `graph`, the endpoint
    /// that the host holds for the session. The tool makes no endpoint of its
    /// own, so the host's tunnel, its own group and the group of the tool are
    /// one endpoint, with one schema, one gate schema, one set of marks and
    /// one symbol catalog. Each other operation of the package is a field of
    /// that group.
    ///
    /// - Parameters:
    ///   - context: The `CodeContext` that each operation calls.
    ///   - graph: The host's `codeContext` endpoint over `context`, which the
    ///     group of the tool gives.
    ///   - includesSchemaInInstructions: Whether FoundationModels adds the
    ///     schema of the tool to the prompt. A host that gives the operations
    ///     to the model in its own instructions can make this `false`.
    /// - Returns: The `code` tool, the one name of `toolNames`.
    /// - Throws: `SchemaFusionError` or `GenerationSchema.SchemaError` when the
    ///   schema fusion of the tool fails.
    public static func make<Connection: LanguageServerConnection>(
        context: CodeContext<Connection>,
        graph: CodeContextGraph,
        includesSchemaInInstructions: Bool = CodeContextDefaults.includesSchemaInInstructions
    ) throws -> [any Tool] {
        [
            CodeContextGroupTool(
                operationTool: try CodeTool.make(
                    context: CodeContextToolContext(operating: context),
                    includesSchemaInInstructions: includesSchemaInInstructions),
                graph: graph)
        ]
    }
}
