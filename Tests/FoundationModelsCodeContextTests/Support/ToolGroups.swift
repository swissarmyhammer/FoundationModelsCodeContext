import FoundationModels
import FoundationModelsCodeContext
import FoundationModelsExtras

/// The groups of the unified GraphQL namespace that a host collects from the
/// tools of `CodeContextTools.make`, as Multitool collects the groups of a
/// capability.
///
/// This file uses a plain `import FoundationModelsCodeContext`, not
/// `@testable import`, so the lookup uses only the public API, as a host
/// outside this module does.
enum ToolGroups {
    /// Makes the tools over `context` and the host's `graph`, and collects
    /// the group of each tool that gives one.
    ///
    /// - Parameters:
    ///   - context: The context that the tools operate on.
    ///   - graph: The host's endpoint over `context`, which the group gives.
    /// - Returns: The groups of the tools, in the order of the tools.
    /// - Throws: The error that `CodeContextTools.make` throws.
    static func collected<Connection: LanguageServerConnection>(
        from context: CodeContext<Connection>, graph: CodeContextGraph
    ) throws -> [GraphQLCatalogGroup] {
        try CodeContextTools.make(context: context, graph: graph).flatMap { tool in
            (tool as? any GraphQLCatalogGroupProviding)?.graphQLGroups ?? []
        }
    }
}
