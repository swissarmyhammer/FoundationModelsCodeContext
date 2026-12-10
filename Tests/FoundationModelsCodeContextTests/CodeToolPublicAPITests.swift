import Foundation
import FoundationModels
import FoundationModelsCodeContext
import FoundationModelsExtras
import Testing

/// Proves that a host outside this module can make the `code` tool of a
/// `CodeContext` with only the public API, and see its operations as an
/// `OperationDescribing`, as Multitool's mount does.
///
/// This file uses a plain `import FoundationModelsCodeContext`, not
/// `@testable import`, and it does not import `Operations`. If `CodeTool`,
/// `CodeTool.name`, `CodeTool.operationNames` or `CodeTool.make` stops being
/// public, this file does not compile.
struct CodeToolPublicAPITests {
    /// The length of each vector that the embedder returns.
    private static let embeddingDimension = 8

    /// Opens a `CodeContext` with the public API, makes the `code` tool of
    /// it, and gives the tool to `body`.
    ///
    /// The workspace has no project-marker file, so no language server
    /// starts. Auto-install is off, so the test runs no installer.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withPublicTool(_ body: (any OperationDescribing) throws -> Void) async throws {
        try await withTemporaryWorkspace { root in
            let embedder = CallerDefinedEmbedder(vectorLength: embeddingDimension)
            let manager = await CodeContextManager(
                embedder: embedder,
                selection: unusedSelection,
                autoInstall: LspAutoInstall(isEnabled: false),
                eventSource: nil
            )
            try await withAsyncCleanup {
                try body(try CodeTool.make(context: try await manager.context(for: root)))
            } cleanup: {
                await manager.shutdown()
            }
        }
    }

    @Test
    func publicFactoryGivesTheToolOfItsName() async throws {
        try await Self.withPublicTool { tool in
            #expect(tool.name == CodeTool.name)
        }
    }

    @Test
    func aHostSeesEachOperationOfTheToolInTheModelView() async throws {
        try await Self.withPublicTool { tool in
            #expect(tool.modelOperationDescriptors.map(\.opString) == CodeTool.operationNames)
        }
    }
}
