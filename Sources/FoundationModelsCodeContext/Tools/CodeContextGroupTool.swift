import FoundationModels
import FoundationModelsExtras
import Operations

/// A tool of this package that also gives the group `code` of the unified
/// GraphQL namespace of a host (Extras `docs/SHARED-SURFACES.md`, "The
/// unified namespace", part 5).
///
/// A host finds the group with `tool as? any GraphQLCatalogGroupProviding`.
/// The group is ``CodeContextGraph/catalogGroup`` of the endpoint that the
/// host gave to `CodeContextTools.make(context:graph:includesSchemaInInstructions:)`,
/// so the tool makes no second endpoint and the package has one group value.
///
/// The tool is the fused tool beneath, unchanged for a model and for a host:
/// each member of `Tool`, `OperationDescribing` and `BackgroundTool` that
/// `OperationTool` gives is the member of the tool beneath. The tool is not a
/// `ForkableTool`: the context of the tool beneath is not a
/// `ForkableContext`, so its fork has the same context and the same retry
/// state, which is the tool unchanged, as a host uses each tool that is not
/// a `ForkableTool`.
struct CodeContextGroupTool: OperationDescribing, BackgroundTool, GraphQLCatalogGroupProviding {
    /// The payload of a call: the `op` and the parameters of the operation.
    typealias Arguments = GeneratedContent

    /// The JSON text of the result, or a corrective message.
    typealias Output = String

    /// The fused tool that runs each call.
    let operationTool: OperationTool<CodeContextToolContext>

    /// The endpoint of the group: the host's endpoint, over the same
    /// `CodeContext` as the tool.
    let graph: CodeContextGraph

    /// The name of the tool beneath.
    var name: String {
        operationTool.name
    }

    /// The description of the tool beneath.
    var description: String {
        operationTool.description
    }

    /// The fused schema of the tool beneath.
    var parameters: GenerationSchema {
        operationTool.parameters
    }

    /// Whether FoundationModels adds the schema of the tool beneath to the
    /// prompt, as the host chose.
    var includesSchemaInInstructions: Bool {
        operationTool.includesSchemaInInstructions
    }

    /// The descriptor of each operation of the tool beneath.
    var operationDescriptors: [OperationDescriptor] {
        operationTool.operationDescriptors
    }

    /// The group `code`, the one group of the package.
    var graphQLGroups: [GraphQLCatalogGroup] {
        [graph.catalogGroup]
    }

    /// Gives the payload that the tool beneath decodes: for `get blastradius`,
    /// a bare text for `paths` is a list of one path
    /// (`GetBlastradiusOperation.wrappingBarePaths(in:)`). A call of another
    /// operation stays as it is.
    ///
    /// - Parameter arguments: The payload with the `op` key.
    /// - Returns: The payload for the tool beneath.
    private func readingPaths(in arguments: GeneratedContent) -> GeneratedContent {
        GetBlastradiusOperation.wrappingBarePaths(in: arguments)
    }

    /// Runs one model call on the tool beneath.
    ///
    /// - Parameter arguments: The payload with the `op` key.
    /// - Returns: The JSON text of the result, or a corrective message.
    /// - Throws: What the tool beneath throws.
    func call(arguments: GeneratedContent) async throws -> String {
        try await operationTool.call(arguments: readingPaths(in: arguments))
    }

    /// Runs one operation of the tool beneath for a host.
    ///
    /// - Parameter arguments: The payload with the `op` key.
    /// - Returns: The JSON text of the result.
    /// - Throws: What the tool beneath throws.
    func perform(_ arguments: GeneratedContent) async throws -> String {
        try await operationTool.perform(readingPaths(in: arguments))
    }

    /// The descriptor of the operation that a call of the tool beneath runs,
    /// after the aliases and the forgiving match of its resolver.
    ///
    /// - Parameter arguments: The payload with the `op` key.
    /// - Returns: The descriptor, or `nil` when the payload names no
    ///   operation of the tool.
    func operationDescriptor(for arguments: GeneratedContent) -> OperationDescriptor? {
        operationTool.operationDescriptor(for: arguments)
    }

    /// The mount that the tool beneath declares for the operation of a call.
    ///
    /// - Parameter arguments: The payload with the `op` key.
    /// - Returns: The mount of the called operation.
    func mount(for arguments: GeneratedContent) -> ToolMount? {
        operationTool.mount(for: arguments)
    }
}
