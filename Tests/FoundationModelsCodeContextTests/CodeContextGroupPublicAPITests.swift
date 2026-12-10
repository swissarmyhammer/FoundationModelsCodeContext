import Foundation
import FoundationModels
import FoundationModelsCodeContext
import FoundationModelsExtras
import Testing

/// Proves that a host outside this module finds the group `code` of the
/// unified GraphQL namespace with only the public API: on the tools of
/// `CodeContextTools.make`, and on the endpoint.
///
/// This file uses a plain `import FoundationModelsCodeContext`, not
/// `@testable import`. If the group stops being public, this file does not
/// compile, or its tests fail.
struct CodeContextGroupPublicAPITests {
    /// The length of each vector that the embedder returns.
    private static let embeddingDimension = 8

    /// The name of the group.
    private static let groupName = "code"

    /// A host finds the one group `code` on the tools, as Multitool collects
    /// the groups of a capability.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theToolsGiveTheGroupToAHost() async throws {
        try await Self.withContext { context in
            let groups = try ToolGroups.collected(from: context, graph: try CodeContextGraph(context: context))

            #expect(groups.map(\.name) == [Self.groupName])
        }
    }

    /// A host that makes the endpoint itself reads the same group on it.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theEndpointGivesTheGroupToAHost() async throws {
        try await Self.withContext { context in
            let graph = try CodeContextGraph(context: context)

            #expect(graph.catalogGroup.name == Self.groupName)
        }
    }

    /// A host composes the group with no context, before a session exists,
    /// through the schema-only form.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theSchemaOnlyGroupIsPublic() throws {
        #expect(try CodeContextGraph.schemaOnlyGroup().name == Self.groupName)
    }

    /// Opens a `CodeContext` with the public API over an empty workspace, and
    /// gives it to `body`.
    ///
    /// The workspace has no project-marker file, so no language server starts.
    /// Auto-install is off, so the test runs no installer.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withContext(
        _ body: (CodeContext<ProcessLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            let embedder = CallerDefinedEmbedder(vectorLength: embeddingDimension)
            let manager = await CodeContextManager(
                embedder: embedder,
                selection: unusedSelection,
                autoInstall: LspAutoInstall(isEnabled: false),
                eventSource: nil
            )
            let context = try await manager.context(for: root)
            try await withAsyncCleanup {
                try await body(context)
            } cleanup: {
                await manager.shutdown()
            }
        }
    }
}
