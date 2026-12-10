import FoundationModelsExtras
import Operations

/// The static definition of one fused tool of this package: its name, its
/// alias tables and its operations, which need no `CodeContext`.
///
/// `CodeSearchTool`, `CodeNavigationTool` and `CodeIndexTool` each state it.
/// The field view of a definition gives the marks of the `codeContext`
/// endpoint without a tool, thus without a context
/// (`CodeContextGraph.derivedFieldMarks()`).
internal protocol CodeContextToolDefinition {
    /// The model-facing name of the tool.
    static var name: String { get }

    /// The verb aliases of the tool, from the alias to the real verb.
    static var verbAliases: [String: String] { get }

    /// The noun aliases of the tool, from the alias to the real noun.
    static var nounAliases: [String: String] { get }

    /// Gives the operations of the tool, in the order of the fused schema.
    ///
    /// - Returns: The type-erased operations.
    static func operations() -> [AnyOperation<CodeContextToolContext>]
}

extension CodeContextToolDefinition {
    /// The descriptors of the operations of the GraphQL group of the tool:
    /// each operation whose exposure includes GraphQL, with the aliases of
    /// the resolver of the tool. It is the `fieldOperationDescriptors` of
    /// the tool that `make(context:)` gives, built with no tool and no
    /// context.
    static var fieldOperationDescriptors: [OperationDescriptor] {
        OperationDescriptor.descriptors(
            of: operations(), resolver: OperationResolver(verbAliases: verbAliases, nounAliases: nounAliases)
        ).filter(\.exposure.includesGraphQL)
    }
}

extension CodeSearchTool: CodeContextToolDefinition {}

extension CodeNavigationTool: CodeContextToolDefinition {}

extension CodeIndexTool: CodeContextToolDefinition {}
