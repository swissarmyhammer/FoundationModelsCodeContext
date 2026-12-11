import FolderWatch
import Foundation
import Testing

@testable import FoundationModelsCodeContext

extension SystemFolderWatchers {
    /// The test of `Watcher` against the real FSEvents API of the operating system.
    ///
    /// The unit target drives `Watcher` with `FakeFileEventSource` and `ManualClock`, thus it never
    /// starts a real event stream. This suite lives in the `IntegrationTests` nested package, so a
    /// root `swift test` never runs it. Run it with `swift test --package-path IntegrationTests`.
    /// It is a child of `SystemFolderWatchers`, so it never runs at the same time as
    /// `OneFolderWatcherTests`, which counts the live watchers of the system in the process.
    ///
    /// Each test gives its own `FolderWatcher` to `FSEventsFileEventSource`, and writes only after that
    /// watcher proves the root live (`FolderWatchState.live`): an event of the root itself came from
    /// the running stream. A change before the proof can be lost, and a time guess proves nothing.
    /// The tests do not share one watcher: a watch of a new folder by a different test changes the
    /// stream of a shared watcher, and each change of the stream makes the root not live again.
    ///
    /// Each test reads the dirty files of the store, not one raw event. A raw `.changed` event of the
    /// path and a compare of the workspace (`.eventsLost`, which FolderWatch gives when FSEvents tells
    /// of lost events) each mark the file dirty. The test writes each file one time: a change that
    /// neither path reports is a defect of the watcher, and the test fails for it.
    ///
    /// ## The source of the bounds
    ///
    /// A scratch run of 2026-12-09 (^kd9vcrh) measured the start of a watch of a fresh workspace,
    /// with its own `FolderWatcher` and a debounce of 200 ms. It ran 10 trials one at a time, then 5
    /// rounds of 4 trials at the same time. The test bounds take each maximum with a margin of 2:
    ///
    /// - From `Watcher.start()` until the root is live: at most 0.34 s on this Mac (30 processors,
    ///   load average 40 to 43), and at most 18.8 s on the loaded remote Mac m3u1 (32 processors,
    ///   load average 25 to 19).
    /// - From the one write after the proof until the raw event of the file: at most 0.035 s on this
    ///   Mac (load average 61 to 71), and 0.17 s to 50.5 s on m3u1 (load average 18.6 to 10.6). The
    ///   file was dirty in the store at most 0.354 s and 50.7 s after the write. The 4 trials of a
    ///   round on m3u1 got their events at the same time, thus fseventsd was slow for the whole
    ///   machine. Each write of the 60 trials got its own raw event, and no lost events came after a
    ///   write.
    internal struct RealFSEventsWatcherTests {
        /// The time that the test waits for its `FolderWatcher` to prove the root live: 2 times the
        /// 18.8 s maximum of the measurement in the type documentation, rounded up to 40 s.
        private static let liveBudget: Duration = .seconds(40)

        /// The time that the test waits for the file to be dirty after the write: 2 times the 50.5 s
        /// maximum of the measurement in the type documentation, rounded up to the next 10 s.
        private static let deliveryBudget: Duration = .seconds(110)

        /// The time limit of each test, in whole minutes, the unit of `TimeLimitTrait`: the 150 s of
        /// `liveBudget` and `deliveryBudget`, rounded up, which leaves the rest of the third minute for
        /// the setup and the stop of the watcher.
        internal static let timeLimitMinutes = 3

        /// The time between two checks of the state of the root, and of the dirty files. It is the
        /// debounce interval: a file cannot be dirty sooner than one quiet window after its event.
        private static let pollInterval = debounceInterval

        /// The quiet time that the watcher waits before it flushes a batch of events.
        private static let debounceInterval: Duration = .milliseconds(200)

        /// The content of the file that the test writes.
        private static let fileContent = "fn a() {}"

        /// The files of the folder that the move test moves into the watched root.
        private static let movedFolderFiles: Set<String> = ["moved/a.rs", "moved/inner/b.py"]

        @Test(.timeLimit(.minutes(RealFSEventsWatcherTests.timeLimitMinutes)))
        internal func realFSEventsDetectsFileWriteAndMarksItDirty() async throws {
            try await withTemporaryWorkspace { root in
                let dirty = try await Self.withLiveWatcher(of: root) { store in
                    try write(Self.fileContent, to: "a.rs", in: root)
                    return try await Self.waitForDirtyFiles(["a.rs"], in: store)
                }

                #expect(dirty == ["a.rs"])
            }
        }

        @Test(.timeLimit(.minutes(RealFSEventsWatcherTests.timeLimitMinutes)))
        internal func realFSEventsFindsEachFileOfAFolderMovedIntoTheRoot() async throws {
            try await withTemporaryWorkspace { workspace in
                let root = workspace.appendingPathComponent("root")
                let outside = workspace.appendingPathComponent("outside")
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                for path in Self.movedFolderFiles {
                    try write(Self.fileContent, to: path, in: outside)
                }

                let dirty = try await Self.withLiveWatcher(of: root) { store in
                    try FileManager.default.moveItem(at: outside.appendingPathComponent("moved"), to: root.appendingPathComponent("moved"))
                    return try await Self.waitForDirtyFiles(Self.movedFolderFiles, in: store)
                }

                #expect(dirty == Self.movedFolderFiles)
            }
        }

        /// Starts a watcher of `root` with its own `FolderWatcher`, waits until that `FolderWatcher`
        /// proves the root live, and runs `body`. The watcher stops on every exit path, and its
        /// watch and its flush end before the workspace is removed.
        /// - Parameters:
        ///   - root: The workspace root to watch.
        ///   - body: The change of the test and its check, given the store of the watcher.
        /// - Returns: The result of `body`.
        /// - Throws: When the store cannot be made, the root is not live in `liveBudget`, or `body`
        ///   throws.
        private static func withLiveWatcher<T>(of root: URL, _ body: (Store) async throws -> T) async throws -> T {
            let folderWatcher = FolderWatcher()
            let store = try Store(rootDirectory: root)
            let watcher = Watcher(
                store: store,
                rootDirectory: root,
                eventSource: FSEventsFileEventSource(watcher: folderWatcher),
                debounceInterval: debounceInterval,
                nudgeWorkers: {}
            )
            await watcher.start()
            return try await withAsyncCleanup {
                try #require(
                    try await isLive(root, in: folderWatcher),
                    "the FolderWatcher did not prove the root live in \(liveBudget)"
                )
                return try await body(store)
            } cleanup: {
                await watcher.stopAndWaitForFlush()
            }
        }

        /// Polls the state of `root` in `folderWatcher` until it is live or `liveBudget` elapses.
        /// - Parameters:
        ///   - root: The watched root.
        ///   - folderWatcher: The `FolderWatcher` of the watcher of the test.
        /// - Returns: `true` when the root became live in the budget.
        /// - Throws: When the test is cancelled.
        private static func isLive(_ root: URL, in folderWatcher: FolderWatcher) async throws -> Bool {
            let key = FolderWatcher.folderURL(ofEventPath: FolderWatcher.eventPath(of: root))
            return try await poll(budget: liveBudget, interval: pollInterval) {
                folderWatcher.states[key] == .live
            }
        }

        /// Polls the dirty files of `store` until they are `expected` or `deliveryBudget` elapses.
        /// - Parameters:
        ///   - expected: The files that the change of the test makes dirty.
        ///   - store: The store of the watcher.
        /// - Returns: Each file that became dirty in the budget.
        /// - Throws: When the store cannot be read, or the test is cancelled.
        private static func waitForDirtyFiles(_ expected: Set<String>, in store: Store) async throws -> Set<String> {
            var dirty: Set<String> = []
            try await poll(budget: deliveryBudget, interval: pollInterval) {
                dirty.formUnion(try await store.drainTsDirty())
                return dirty == expected
            }
            return dirty
        }
    }
}
