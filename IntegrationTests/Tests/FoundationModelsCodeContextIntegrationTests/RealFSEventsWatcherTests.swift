import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// The test of `Watcher` against the real FSEvents API of the operating system.
///
/// The unit target drives `Watcher` with `FakeFileEventSource` and `ManualClock`, thus it never
/// starts a real event stream. This suite lives in the `IntegrationTests` nested package, so a
/// root `swift test` never runs it. It depends on the delivery of events by `fseventsd`. That
/// delivery is slow and intermittent when many tests run at the same time in one process.
/// Run it with `swift test --package-path IntegrationTests`.
internal struct RealFSEventsWatcherTests {
    /// The time after which the test gives up when no event comes.
    ///
    /// On a machine with a high load, `fseventsd` is slow and can lose an event. A measurement
    /// with a bare FSEvents stream on a machine with a load average of 16 to 24 gave a latency
    /// from 0.5 to 9.6 seconds for one write, and two of six writes got no event in 60 seconds.
    /// The test writes the file again each `rewriteInterval`, and under that load it got its
    /// event after 2 to 30 seconds. Thus this budget is longer than a few seconds. It stays in the
    /// time limit of the test.
    private static let deliveryBudget: Duration = .seconds(30)

    /// The time between two writes of the same file. It is longer than the debounce interval, thus
    /// a new write cannot restart the quiet-window timer of the watcher without end.
    private static let rewriteInterval: Duration = .seconds(2)

    /// The time between two checks of the dirty files.
    private static let pollInterval: Duration = .milliseconds(200)

    /// The time that the stream needs to finish its registration before the first write.
    private static let registrationDelay: Duration = .milliseconds(500)

    /// The quiet time that the watcher waits before it flushes a batch of events.
    private static let debounceInterval: Duration = .milliseconds(200)

    /// The content of the file that the test writes.
    private static let fileContent = "fn a() {}"

    @Test(.timeLimit(.minutes(1)))
    internal func realFSEventsDetectsFileWriteAndMarksItDirty() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let watcher = Watcher(
                store: store,
                rootDirectory: root,
                debounceInterval: Self.debounceInterval,
                nudgeWorkers: {}
            )
            await watcher.start()

            // The watcher stops on every exit path, before the workspace is removed.
            let dirty = try await withAsyncCleanup {
                try await Self.waitForDirtyFile(store: store, root: root)
            } cleanup: {
                await watcher.stop()
            }

            #expect(dirty == ["a.rs"])
        }
    }

    /// The files of the folder that the move test moves into the watched root.
    private static let movedFolderFiles: Set<String> = ["moved/a.rs", "moved/inner/b.py"]

    @Test(.timeLimit(.minutes(1)))
    internal func realFSEventsFindsEachFileOfAFolderMovedIntoTheRoot() async throws {
        try await withTemporaryWorkspace { workspace in
            let root = workspace.appendingPathComponent("root")
            let outside = workspace.appendingPathComponent("outside")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for path in Self.movedFolderFiles {
                try write(Self.fileContent, to: path, in: outside)
            }
            let store = try Store(rootDirectory: root)
            let watcher = Watcher(store: store, rootDirectory: root, debounceInterval: Self.debounceInterval, nudgeWorkers: {})
            await watcher.start()

            // The watcher stops on every exit path, before the workspace is removed.
            let dirty = try await withAsyncCleanup {
                try await Task.sleep(for: Self.registrationDelay)
                try FileManager.default.moveItem(at: outside.appendingPathComponent("moved"), to: root.appendingPathComponent("moved"))
                var dirty: Set<String> = []
                try await poll(budget: Self.deliveryBudget, interval: Self.pollInterval) {
                    dirty.formUnion(try await store.drainTsDirty())
                    return dirty == Self.movedFolderFiles
                }
                return dirty
            } cleanup: {
                await watcher.stop()
            }

            #expect(dirty == Self.movedFolderFiles)
        }
    }

    /// Writes the file of the test, and polls the store until the watcher marks a file dirty or
    /// `deliveryBudget` elapses.
    /// - Parameters:
    ///   - store: The store of the watcher.
    ///   - root: The workspace root that the watcher watches.
    /// - Returns: The dirty files, or an empty array when no file became dirty in the budget.
    /// - Throws: When the file cannot be written, the store cannot be read, or the test is
    ///   cancelled.
    private static func waitForDirtyFile(store: Store, root: URL) async throws -> [String] {
        // The stream needs a moment to register. This is the same order as the start of the
        // production code.
        try await Task.sleep(for: Self.registrationDelay)

        try write(fileContent, to: "a.rs", in: root)

        // A single write can race the registration of the stream and be lost. Thus the test
        // writes the same content again when the last write gets no answer.
        let clock = ContinuousClock()
        var lastWrite = clock.now
        var dirty: [String] = []
        try await poll(budget: Self.deliveryBudget, interval: Self.pollInterval) {
            dirty = try await store.drainTsDirty()
            if dirty.isEmpty, lastWrite.duration(to: clock.now) > rewriteInterval {
                try write(fileContent, to: "a.rs", in: root)
                lastWrite = clock.now
            }
            return !dirty.isEmpty
        }
        return dirty
    }
}
