import FolderWatch
import Foundation
import FoundationModelsCodeContext
import Testing

extension SystemFolderWatchers {
    /// Proves that this package makes no `FolderWatcher` of its own: a context, and a manager that
    /// opens a context, watch through the one watcher that the host gives, and the process keeps one
    /// watcher of the system.
    ///
    /// Each test makes its own host watcher, the same as `HostFolderWatcher.shared` of a host. That
    /// is a real watcher of the system FSEvents service, so this suite lives in the `IntegrationTests`
    /// nested package. Run it with `swift test --package-path IntegrationTests`.
    ///
    /// The measure is `FolderWatcher.liveSystemWatcherCount`, a count of the whole process. Two
    /// things keep it to the watchers of the test:
    ///
    /// - The suite is a child of `SystemFolderWatchers`, which is serialized. Thus no other test that
    ///   makes a watcher of the system runs while a test of this suite reads the count.
    /// - A released watcher can stay alive for a moment while a job on one of its queues holds it.
    ///   Thus each test waits, before its first reading, until its host watcher is the one live
    ///   watcher of the system, so the watcher of an earlier test cannot end between the two readings.
    ///
    /// This file uses a plain `import FoundationModelsCodeContext`, so it sees the public API as a host
    /// sees it. The workspaces have no project-marker file, thus no language server starts. Auto-install
    /// is off, thus the tests run no installer.
    internal struct OneFolderWatcherTests {
        /// The live watchers of the system in a process whose host made one watcher.
        private static let oneHostWatcher = 1

        /// The time that a test waits for a watcher that an earlier test released to end. FolderWatch
        /// states that such a watcher stays alive only "for a moment", while a job on one of its queues
        /// holds it. The budget is far more than a moment, and it leaves most of the time limit of
        /// the test for the test itself.
        private static let settleBudget: Duration = .seconds(10)

        @Test(.timeLimit(.minutes(1)))
        internal func aContextWithTheHostWatcherMakesNoOtherSystemWatcher() async throws {
            try await withTemporaryWorkspace { root in
                let source = FSEventsFileEventSource(watcher: FolderWatcher())
                let before = try await Self.settledSystemWatcherCount()

                let context = try await CodeContext(
                    rootDirectory: root,
                    embedder: nil,
                    selection: unusedSelection,
                    autoInstall: LspAutoInstall(isEnabled: false),
                    eventSource: source
                )
                let after = FolderWatcher.liveSystemWatcherCount
                await context.stop()

                #expect(after == before)
            }
        }

        @Test(.timeLimit(.minutes(1)))
        internal func aManagerThatOpensAContextWithTheHostWatcherMakesNoOtherSystemWatcher() async throws {
            try await withTemporaryWorkspace { root in
                let source = FSEventsFileEventSource(watcher: FolderWatcher())
                let before = try await Self.settledSystemWatcherCount()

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

        /// Waits until the host watcher of the test is the one live watcher of the system in the
        /// process, and gives that count.
        /// - Returns: `FolderWatcher.liveSystemWatcherCount`, which is `oneHostWatcher`.
        /// - Throws: When a watcher of an earlier test is still alive after `settleBudget`, or the
        ///   test is cancelled.
        private static func settledSystemWatcherCount() async throws -> Int {
            try #require(
                try await poll(budget: settleBudget) {
                    FolderWatcher.liveSystemWatcherCount == oneHostWatcher
                },
                "a watcher of the system other than the host watcher stayed alive for \(settleBudget)"
            )
            return FolderWatcher.liveSystemWatcherCount
        }
    }
}
