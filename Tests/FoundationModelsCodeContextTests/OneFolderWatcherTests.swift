import FolderWatch
import Foundation
import FoundationModelsCodeContext
import Testing

/// Proves that this package makes no `FolderWatcher` of its own: a context, and a manager that
/// opens a context, watch through the one watcher that the host gives, and the process keeps one
/// watcher of the system.
///
/// The measure is `FolderWatcher.liveSystemWatcherCount`, a count of the whole process. The suite
/// is serialized, and both tests share one host watcher that lives for the whole process, the same
/// as a host's one watcher. Thus no watcher of this suite ends while a test reads the count. No
/// other test of this target makes a watcher of the system: `FSEventsFileEventSourceTests` gives
/// its watchers `GivenFolderEvents`, which is not a system service and is not in the count.
///
/// This file uses a plain `import FoundationModelsCodeContext`, so it sees the public API as a host
/// sees it. The workspaces have no project-marker file, thus no language server starts. Auto-install
/// is off, thus the tests run no installer.
@Suite(.serialized)
struct OneFolderWatcherTests {
    /// The one watcher of the system of this test process, the same as `HostFolderWatcher.shared`
    /// of a host.
    private static let hostWatcher = FolderWatcher()

    @Test
    func aContextWithTheHostWatcherMakesNoOtherSystemWatcher() async throws {
        try await withTemporaryWorkspace { root in
            let source = FSEventsFileEventSource(watcher: Self.hostWatcher)
            let before = FolderWatcher.liveSystemWatcherCount
            try #require(before >= 1)

            let context = try await CodeContext(
                rootDirectory: root,
                embedder: nil,
                selection: unusedSelection,
                autoInstall: LspAutoInstall(isEnabled: false),
                eventSource: source
            )
            let after = FolderWatcher.liveSystemWatcherCount
            withExtendedLifetime(context) {}

            #expect(after == before)
        }
    }

    @Test
    func aManagerThatOpensAContextWithTheHostWatcherMakesNoOtherSystemWatcher() async throws {
        try await withTemporaryWorkspace { root in
            let source = FSEventsFileEventSource(watcher: Self.hostWatcher)
            let before = FolderWatcher.liveSystemWatcherCount
            try #require(before >= 1)

            let manager = await CodeContextManager(
                embedder: nil,
                selection: unusedSelection,
                autoInstall: LspAutoInstall(isEnabled: false),
                eventSource: source
            )
            _ = try await manager.context(for: root)
            let after = FolderWatcher.liveSystemWatcherCount
            await manager.shutdown()

            #expect(after == before)
        }
    }
}
