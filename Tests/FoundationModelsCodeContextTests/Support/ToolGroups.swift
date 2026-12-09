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
    /// Makes the tools over `context`, and collects the group of each tool
    /// that gives one.
    ///
    /// - Parameter context: The context that the tools operate on.
    /// - Returns: The groups of the tools, in the order of the tools.
    /// - Throws: The error that `CodeContextTools.make` throws.
    static func collected<Connection: LanguageServerConnection>(
        from context: CodeContext<Connection>
    ) throws -> [GraphQLCatalogGroup] {
        try CodeContextTools.make(context: context).flatMap { tool in
            (tool as? any GraphQLCatalogGroupProviding)?.graphQLGroups ?? []
        }
    }
}
