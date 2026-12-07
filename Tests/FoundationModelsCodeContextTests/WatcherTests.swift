import Foundation
import InMemoryLogging
import Logging
import Testing

@testable import FoundationModelsCodeContext

/// Tests for `Watcher`: debounce coalescing of a burst of events into one
/// flush, the file→dirty, folder→compare, missing→delete-cascade and
/// lost-events→reconcile flows, and
/// gitignore/`.code-context/`/extension filtering — driven entirely against
/// `FakeFileEventSource` and a `ManualClock` so no test waits on real
/// wall-clock time or the real FSEvents API. The test against the real
/// FSEvents API lives in `RealFSEventsWatcherTests` in the `IntegrationTests`
/// nested package.
struct WatcherTests {
    /// Counts `nudgeWorkers` invocations, so tests can assert "exactly one
    /// nudge per flush" without a real indexing worker to observe.
    private actor NudgeCounter {
        private(set) var count = 0
        func increment() { count += 1 }
    }

    /// Builds a `Watcher` wired to a fresh `FakeFileEventSource` and the
    /// given `ManualClock`, started and ready to receive `emit(_:)` calls.
    /// Shared setup for every fake-driven test below.
    private static func makeStartedWatcher(
        store: Store,
        rootDirectory: URL,
        clock: ManualClock,
        debounceInterval: Duration = .seconds(1),
        nudgeWorkers: @escaping @Sendable () async -> Void = {}
    ) async -> (watcher: Watcher, eventSource: FakeFileEventSource) {
        let eventSource = FakeFileEventSource()
        let watcher = Watcher(
            store: store,
            rootDirectory: rootDirectory,
            eventSource: eventSource,
            clock: clock,
            debounceInterval: debounceInterval,
            nudgeWorkers: nudgeWorkers
        )
        await watcher.start()
        return (watcher, eventSource)
    }

    /// The time that a second `start()` call gets to run while the first call
    /// waits at the gate of the source. The result of a correct watcher does
    /// not depend on this time. A watcher that starts the source again needs
    /// the time to show the second start.
    private static let secondStartRunTime = Duration.milliseconds(100)

    /// Builds a `Watcher` wired to `eventSource` and a fresh `ManualClock`,
    /// not yet started.
    private static func makeWatcher(store: Store, rootDirectory: URL, eventSource: any FileEventSource) -> Watcher {
        Watcher(store: store, rootDirectory: rootDirectory, eventSource: eventSource, clock: ManualClock(), nudgeWorkers: {})
    }

    @Test
    func startCallsTheEventSourceOnTheStartQueueAndNotOnTheCooperativePool() async throws {
        try await withTemporaryWorkspace { root in
            let source = RecordingFileEventSource()
            let watcher = Self.makeWatcher(store: try Store(rootDirectory: root), rootDirectory: root, eventSource: source)

            await watcher.start()

            let expected = FileEventSourceStartRecord(isMainThread: false, queueLabel: Watcher.eventSourceStartQueueLabel)
            #expect(source.startRecords == [expected])
        }
    }

    @Test
    func stopWhileTheSourceStartsStopsTheSubscriptionThatTheSourceReturns() async throws {
        try await withTemporaryWorkspace { root in
            let source = RecordingFileEventSource(isGated: true)
            let watcher = Self.makeWatcher(store: try Store(rootDirectory: root), rootDirectory: root, eventSource: source)
            var startCalls = source.startCalls.makeAsyncIterator()

            let startTask = Task { await watcher.start() }
            await startCalls.next()
            await watcher.stop()
            source.openGate()
            await startTask.value

            #expect(source.stoppedSubscriptionCount == 1)
        }
    }

    @Test
    func startWhileTheSourceStartsDoesNotStartTheSourceAgain() async throws {
        try await withTemporaryWorkspace { root in
            let source = RecordingFileEventSource(isGated: true)
            let watcher = Self.makeWatcher(store: try Store(rootDirectory: root), rootDirectory: root, eventSource: source)
            var startCalls = source.startCalls.makeAsyncIterator()

            let firstStartTask = Task { await watcher.start() }
            await startCalls.next()
            let secondStartTask = Task { await watcher.start() }
            // The second call runs while the first call waits at the gate. Then the gate opens
            // for two calls, thus a second start of the source cannot wait for ever.
            try await Task.sleep(for: Self.secondStartRunTime)
            source.openGate()
            source.openGate()
            await firstStartTask.value
            await secondStartTask.value

            #expect(source.startRecords.count == 1)
            #expect(source.stoppedSubscriptionCount == 0)
        }
    }

    @Test
    func burstOfEventsOnOneFileWithinDebounceWindowProducesOneDirtyMarkAndOneNudge() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "a.rs", in: root)

            let clock = ManualClock()
            let nudges = NudgeCounter()
            let (watcher, eventSource) = await Self.makeStartedWatcher(
                store: store,
                rootDirectory: root,
                clock: clock,
                nudgeWorkers: { await nudges.increment() }
            )

            let fileURL = root.appendingPathComponent("a.rs")
            for _ in 0..<5 {
                await eventSource.emit(RawFileEvent(url: fileURL, kind: .changed))
            }

            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            #expect(try await store.drainTsDirty() == ["a.rs"])
            let nudgeCount = await nudges.count
            #expect(nudgeCount == 1)
        }
    }

    @Test
    func changedEventMarksNewFileDirtyAcrossAllLayers() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "a.rs", in: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("a.rs"), kind: .changed))
            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            #expect(try await store.drainTsDirty() == ["a.rs"])
            #expect(try await store.drainLspDirty() == ["a.rs"])
            #expect(try await store.drainEmbeddingDirty() == ["a.rs"])
        }
    }

    @Test
    func changedEventRedirtiesAPreviouslyFullyIndexedFile() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "a.rs", in: root)
            try await store.markDirty(filePath: "a.rs", contentHash: Data([1]), fileSize: 1)
            try await store.markIndexed(filePath: "a.rs", layer: .treeSitter)
            try await store.markIndexed(filePath: "a.rs", layer: .lsp)
            try await store.markIndexed(filePath: "a.rs", layer: .embedding)
            #expect(try await store.drainTsDirty().isEmpty)

            try write("fn a_modified() {}", to: "a.rs", in: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("a.rs"), kind: .changed))
            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            #expect(try await store.drainTsDirty() == ["a.rs"])
            #expect(try await store.drainLspDirty() == ["a.rs"])
            #expect(try await store.drainEmbeddingDirty() == ["a.rs"])
        }
    }

    @Test
    func aChangedEventForADeletedFileRemovesItsRowAndCascades() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "a.rs", in: root)
            try await store.markDirty(filePath: "a.rs", contentHash: Data([1]), fileSize: 1)
            try await store.write { db in
                try db.execute(
                    sql: """
                        INSERT INTO ts_chunks (file_path, start_byte, end_byte, start_line, end_line, text, symbol_path, kind)
                        VALUES ('a.rs', 0, 10, 1, 1, 'fn a() {}', 'a', 'function')
                        """)
            }

            try FileManager.default.removeItem(at: root.appendingPathComponent("a.rs"))

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("a.rs"), kind: .changed))
            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            let remainingFiles = try await store.read { db in
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM indexed_files") ?? 0
            }
            #expect(remainingFiles == 0)

            let remainingChunks = try await store.read { db in
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM ts_chunks") ?? 0
            }
            #expect(remainingChunks == 0)
        }
    }

    @Test
    func aChangedEventForAFileNeverIndexedAndNotOnDiskIsANoOp() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("ghost.rs"), kind: .changed))
            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            let remainingFiles = try await store.read { db in
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM indexed_files") ?? 0
            }
            #expect(remainingFiles == 0)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aChangedPathWhoseFileIsOnDiskAtTheFlushIsMarkedDirty() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "a.rs", in: root)
            try await store.markDirty(filePath: "a.rs", contentHash: Data([1]), fileSize: 1)
            try await store.markIndexed(filePath: "a.rs", layer: .treeSitter)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            // The flush reads the disk: the file is there, thus the event of
            // the source does not decide a delete.
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("a.rs"), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await store.drainTsDirty() == ["a.rs"])
        }
    }

    @Test
    func eventsUnderGitignoredPathAreIgnored() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("ignored.rs\n", to: ".gitignore", in: root)
            try write("fn ignored() {}", to: "ignored.rs", in: root)
            try write("fn kept() {}", to: "kept.rs", in: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("ignored.rs"), kind: .changed))
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("kept.rs"), kind: .changed))

            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            #expect(try await store.drainTsDirty() == ["kept.rs"])
        }
    }

    @Test
    func eventsUnderCodeContextDirectoryAreIgnored() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn leaked() {}", to: ".code-context/leaked.rs", in: root)

            let clock = ManualClock()
            let (_, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(".code-context/leaked.rs"), kind: .changed))

            // The event was filtered synchronously inside `handleRawEvent`
            // (never entered the pending batch), so no debounce timer was
            // ever started — nothing to advance, the assertion is immediate.
            #expect(try await store.drainTsDirty().isEmpty)
        }
    }

    @Test
    func eventsForUnknownExtensionsAreIgnored() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("not code", to: "notes.txt", in: root)

            let clock = ManualClock()
            let (_, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("notes.txt"), kind: .changed))

            #expect(try await store.drainTsDirty().isEmpty)
        }
    }

    @Test
    func eventsForUppercaseExtensionsAreAccepted() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "Sample.RS", in: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("Sample.RS"), kind: .changed))
            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            #expect(try await store.drainTsDirty() == ["Sample.RS"])
        }
    }

    @Test
    func multipleDistinctFilesInOneWindowAllDirtyWithOneNudge() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "a.rs", in: root)
            try write("struct B {}", to: "b.swift", in: root)

            let clock = ManualClock()
            let nudges = NudgeCounter()
            let (watcher, eventSource) = await Self.makeStartedWatcher(
                store: store,
                rootDirectory: root,
                clock: clock,
                nudgeWorkers: { await nudges.increment() }
            )

            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("a.rs"), kind: .changed))
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("b.swift"), kind: .changed))

            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))
            await watcher.waitForQuiescence()

            #expect(Set(try await store.drainTsDirty()) == ["a.rs", "b.swift"])
            let nudgeCount = await nudges.count
            #expect(nudgeCount == 1)
        }
    }

    // MARK: - Path filter

    /// Starts a watcher on `rootDirectory`, gives one `.changed` event for
    /// each URL of `urls` in order, flushes one debounce window, and gives the
    /// paths that the flush marked dirty.
    ///
    /// The flush waits for a debounce timer, and only an accepted event starts
    /// the timer. Thus `urls` must hold at least one URL that the watcher
    /// accepts.
    /// - Parameters:
    ///   - urls: The URLs of the events.
    ///   - store: The index store of the watcher.
    ///   - rootDirectory: The root of the watcher.
    /// - Returns: The paths that the flush marked dirty for the tree-sitter layer.
    private static func dirtyPaths(afterChangedEventsFor urls: [URL], store: Store, rootDirectory: URL) async throws -> Set<String> {
        let clock = ManualClock()
        let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: rootDirectory, clock: clock)
        for url in urls {
            await eventSource.emit(RawFileEvent(url: url, kind: .changed))
        }
        await Self.flushOneWindow(watcher: watcher, clock: clock)
        await watcher.stop()
        return Set(try await store.drainTsDirty())
    }

    /// Writes `paths` under `root` and gives the URL of each path under `root`.
    /// - Parameters:
    ///   - paths: The relative paths of the files to write.
    ///   - root: The workspace root.
    /// - Returns: The URL of each path, in the order of `paths`.
    private static func writeSourceFiles(_ paths: [String], in root: URL) throws -> [URL] {
        try paths.map { path in
            try write("// \(path)\n", to: path, in: root)
            return root.appendingPathComponent(path)
        }
    }

    @Test
    func eventUnderAGitignoredDirectoryMakesNoRow() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("node_modules/\n", to: ".gitignore", in: root)
            let urls = try Self.writeSourceFiles(["node_modules/x/a.ts", "kept.rs"], in: root)

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: urls, store: store, rootDirectory: root)

            #expect(dirty == ["kept.rs"])
        }
    }

    @Test
    func eventUnderAGitignoredBuildOutputDirectoryMakesNoRow() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("build-out/\n", to: ".gitignore", in: root)
            let urls = try Self.writeSourceFiles(["build-out/a/b.swift", "kept.rs"], in: root)

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: urls, store: store, rootDirectory: root)

            #expect(dirty == ["kept.rs"])
        }
    }

    @Test
    func eventUnderTargetMakesNoRowWhenThereIsNoGitignore() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let urls = try Self.writeSourceFiles(["target/debug/a.rs", "kept.rs"], in: root)

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: urls, store: store, rootDirectory: root)

            #expect(dirty == ["kept.rs"])
        }
    }

    @Test
    func eventWithTheRealPathOfASymlinkedRootMakesARow() async throws {
        try await withSymlinkedWorkspace { link, target in
            let store = try Store(rootDirectory: link)
            try write("fn a() {}", to: "a.rs", in: target)
            let realFileURL = try realPath(of: target.appendingPathComponent("a.rs"))

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: [realFileURL], store: store, rootDirectory: link)

            #expect(dirty == ["a.rs"])
        }
    }

    @Test
    func eventOutsideTheRootAndTheCanonicalRootMakesNoRow() async throws {
        try await withSymlinkedWorkspace { link, target in
            try await withTemporaryWorkspace { outside in
                let store = try Store(rootDirectory: link)
                try write("fn kept() {}", to: "kept.rs", in: target)
                try write("fn outside() {}", to: "outside.rs", in: outside)
                let urls = [
                    try realPath(of: outside.appendingPathComponent("outside.rs")),
                    link.appendingPathComponent("kept.rs"),
                ]

                let dirty = try await Self.dirtyPaths(afterChangedEventsFor: urls, store: store, rootDirectory: link)

                #expect(dirty == ["kept.rs"])
            }
        }
    }

    @Test
    func theWalkAndAWatcherEventGiveOneRowWithOneKeyForASymlinkedRoot() async throws {
        try await withSymlinkedWorkspace { link, target in
            let store = try Store(rootDirectory: link)
            try write("fn a() {}", to: "a.rs", in: target)
            _ = try await Reconciler.reconcile(store: store, rootDirectory: link)
            #expect(try await store.drainTsDirty() == ["a.rs"])
            try await store.markIndexed(filePath: "a.rs", layer: .treeSitter)
            try write("fn a_modified() {}", to: "a.rs", in: target)
            let realFileURL = try realPath(of: target.appendingPathComponent("a.rs"))

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: [realFileURL], store: store, rootDirectory: link)

            #expect(dirty == ["a.rs"])
            let rowKeys = try await store.read { db in
                try String.fetchAll(db, sql: "SELECT file_path FROM indexed_files")
            }
            #expect(rowKeys == ["a.rs"])
        }
    }

    @Test
    func aGitignoreChangeLoadsTheRulesAgainForTheNextEvent() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let urls = try Self.writeSourceFiles(["late.rs", "kept.rs"], in: root)
            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            try write("late.rs\n", to: ".gitignore", in: root)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(".gitignore"), kind: .changed))
            for url in urls {
                await eventSource.emit(RawFileEvent(url: url, kind: .changed))
            }
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await store.drainTsDirty() == ["kept.rs"])
        }
    }

    @Test
    func aGitInfoExcludeChangeLoadsTheRulesAgainForTheNextEvent() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let urls = try Self.writeSourceFiles(["late.rs", "kept.rs"], in: root)
            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)

            try write("late.rs\n", to: ".git/info/exclude", in: root)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(".git/info/exclude"), kind: .changed))
            for url in urls {
                await eventSource.emit(RawFileEvent(url: url, kind: .changed))
            }
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await store.drainTsDirty() == ["kept.rs"])
        }
    }

    @Test
    func anUnreadableRuleFileStartsTheWatcherWithTheHardSkipRules() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "unreadable-rules-\(UUID().uuidString)"
            let ruleFile = "\(directory)/.gitignore"
            try write("kept.rs\n", to: ruleFile, in: root)
            let ruleFileURL = root.appendingPathComponent(ruleFile)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: ruleFileURL.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: ruleFileURL.path) }
            let urls = try Self.writeSourceFiles(["target/debug/a.rs", "node_modules/x/b.ts", "\(directory)/kept.rs"], in: root)

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: urls, store: store, rootDirectory: root)

            #expect(dirty == ["\(directory)/kept.rs"])
            let warnings = Self.watcherWarnings(under: directory).map(\.message.description)
            #expect(warnings.contains("the watcher cannot load the ignore rules and uses only the hidden-path and hard-skip rules"))
        }
    }

    @Test
    func theWatcherAcceptsTheSamePathsAsTheWalker() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try IgnoreRulesTree.write(in: root)
            let walked = Set(try await Walker.walk(rootDirectory: root).files.map(\.relativePath))
            let urls = IgnoreRulesTree.sourceFiles.map { root.appendingPathComponent($0) }

            let dirty = try await Self.dirtyPaths(afterChangedEventsFor: urls, store: store, rootDirectory: root)

            #expect(walked == IgnoreRulesTree.keptFiles)
            #expect(dirty == walked)
        }
    }

    // MARK: - Bursts and failed writes

    /// The number of files in the burst test. A checkout or a venv build
    /// changes thousands of files, thus the flush of the burst is long
    /// enough to get new events while it runs.
    private static let burstFileCount = 2000

    /// The watcher warnings about the files under `directory`.
    ///
    /// The log records of all the tests of the process go into one store.
    /// Each test that calls this function uses a directory name that no other
    /// test uses.
    private static func watcherWarnings(under directory: String) -> [InMemoryLogHandler.Entry] {
        CapturedLogRecords.entries.filter { entry in
            entry.level == .warning
                && entry.metadata[CodeContextTracing.MetadataKey.filePath]?.description.hasPrefix(directory + "/") == true
        }
    }

    /// Advances `clock` past one debounce window and waits until the flush
    /// that it starts is complete.
    private static func flushOneWindow(watcher: Watcher, clock: ManualClock) async {
        await clock.waitForWaiter()
        clock.advance(by: .seconds(1))
        await watcher.waitForQuiescence()
    }

    /// Makes each write of the `indexed_files` table fail with
    /// `SQLITE_CONSTRAINT_TRIGGER` (1811), until `allowIndexedFileWrites(in:)`.
    private static func failIndexedFileWrites(in store: Store) async throws {
        try await store.write { db in
            try db.execute(sql: "CREATE TRIGGER fail_insert BEFORE INSERT ON indexed_files BEGIN SELECT RAISE(ABORT, 'test'); END")
            try db.execute(sql: "CREATE TRIGGER fail_update BEFORE UPDATE ON indexed_files BEGIN SELECT RAISE(ABORT, 'test'); END")
            try db.execute(sql: "CREATE TRIGGER fail_delete BEFORE DELETE ON indexed_files BEGIN SELECT RAISE(ABORT, 'test'); END")
        }
    }

    /// Removes the triggers of `failIndexedFileWrites(in:)`.
    private static func allowIndexedFileWrites(in store: Store) async throws {
        try await store.write { db in
            try db.execute(sql: "DROP TRIGGER fail_insert")
            try db.execute(sql: "DROP TRIGGER fail_update")
            try db.execute(sql: "DROP TRIGGER fail_delete")
        }
    }

    @Test
    func newEventsDuringTheFlushOfABurstLoseNoDirtyMarkAndLogNoWarning() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "burst-\(UUID().uuidString)"
            let paths = (0..<Self.burstFileCount).map { "\(directory)/file\($0).py" }
            for path in paths {
                try write("x = 1\n", to: path, in: root)
            }
            let latePath = "\(directory)/late.py"
            try write("y = 2\n", to: latePath, in: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            for path in paths {
                await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(path), kind: .changed))
            }
            await clock.waitForWaiter()
            clock.advance(by: .seconds(1))

            // Wait until the flush of the burst writes, then give a new event
            // while that flush runs.
            try await waitUntil { try await !store.drainTsDirty().isEmpty }
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(latePath), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(Set(try await store.drainTsDirty()) == Set(paths + [latePath]))
            #expect(Self.watcherWarnings(under: directory).isEmpty)
        }
    }

    @Test
    func aFailedDirtyMarkLogsTheErrorCaseAndTheSQLiteCodeAndTheNextFlushWritesIt() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "failed-mark-\(UUID().uuidString)"
            let path = "\(directory)/a.py"
            try write("x = 1\n", to: path, in: root)
            try await Self.failIndexedFileWrites(in: store)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(path), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            let warnings = Self.watcherWarnings(under: directory)
            #expect(warnings.count == 1)
            #expect(warnings.first?.message.description == "the watcher could not mark a changed file dirty")
            #expect(warnings.first?.metadata[CodeContextTracing.MetadataKey.errorCase]?.description == "storage")
            #expect(warnings.first?.metadata[CodeContextTracing.MetadataKey.databaseStatusCode]?.description == "1811")
            #expect(try await store.drainTsDirty().isEmpty)

            try await Self.allowIndexedFileWrites(in: store)
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await store.drainTsDirty() == [path])
        }
    }

    @Test
    func aFailedDeleteLogsTheErrorCaseAndTheSQLiteCodeAndTheNextFlushDeletesTheFile() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "failed-delete-\(UUID().uuidString)"
            let path = "\(directory)/a.py"
            try await store.markDirty(filePath: path, contentHash: Data([1]), fileSize: 1)
            try await Self.failIndexedFileWrites(in: store)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(path), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            let warnings = Self.watcherWarnings(under: directory)
            #expect(warnings.count == 1)
            #expect(warnings.first?.message.description == "the watcher could not delete a removed file from the index")
            #expect(warnings.first?.metadata[CodeContextTracing.MetadataKey.errorCase]?.description == "storage")
            #expect(warnings.first?.metadata[CodeContextTracing.MetadataKey.databaseStatusCode]?.description == "1811")
            #expect(try await store.drainTsDirty() == [path])

            try await Self.allowIndexedFileWrites(in: store)
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await store.drainTsDirty().isEmpty)
        }
    }

    @Test
    func aWriteThatFailsEachAttemptStopsAfterTheLastAttempt() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "failed-always-\(UUID().uuidString)"
            let path = "\(directory)/a.py"
            try write("x = 1\n", to: path, in: root)
            try await Self.failIndexedFileWrites(in: store)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(path), kind: .changed))
            for _ in 0..<Watcher.maximumWriteAttempts {
                await Self.flushOneWindow(watcher: watcher, clock: clock)
            }

            #expect(Self.watcherWarnings(under: directory).count == Watcher.maximumWriteAttempts)
            #expect(await watcher.pendingEventCount == 0)
        }
    }

    // MARK: - Files that the flush cannot read

    /// Counts the `indexed_files` rows of `filePath`.
    /// - Parameters:
    ///   - filePath: The workspace-relative path of the file.
    ///   - store: The index store to read.
    /// - Returns: The number of rows.
    private static func indexedFileRowCount(ofFilePath filePath: String, store: Store) async throws -> Int {
        try await store.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM \(Schema.IndexedFiles.table) WHERE file_path = ?",
                arguments: [filePath]
            ) ?? 0
        }
    }

    @Test
    func aChangedEventForAPathWithNoFileRemovesTheRowAndLogsNoWarning() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "gone-\(UUID().uuidString)"
            let path = "\(directory)/a.py"
            try await store.markDirty(filePath: path, contentHash: Data([1]), fileSize: 1)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(path), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await Self.indexedFileRowCount(ofFilePath: path, store: store) == 0)
            #expect(Self.watcherWarnings(under: directory).isEmpty)
            let records = CapturedLogRecords.entries(matching: [CodeContextTracing.MetadataKey.filePath: path])
            #expect(!records.isEmpty, "the flush writes a record for the gone file")
            #expect(records.allSatisfy { $0.level == .debug })
        }
    }

    @Test
    func aChangedFileThatTheFlushCannotReadKeepsTheWarningWithTheErrorType() async throws {
        _ = CapturedLogRecords.handler
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let directory = "unreadable-\(UUID().uuidString)"
            let path = "\(directory)/a.py"
            try write("x = 1\n", to: path, in: root)
            try await store.markDirty(filePath: path, contentHash: Data([1]), fileSize: 1)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            try await withPermissions(noAccessPermissions, at: root.appendingPathComponent(path), restoringTo: restoredFilePermissions) {
                await eventSource.emit(RawFileEvent(url: root.appendingPathComponent(path), kind: .changed))
                await Self.flushOneWindow(watcher: watcher, clock: clock)
            }

            #expect(try await Self.indexedFileRowCount(ofFilePath: path, store: store) == 1)
            let warnings = Self.watcherWarnings(under: directory)
            #expect(warnings.map(\.message.description) == ["the watcher cannot read a changed file and skips it in this flush"])
            #expect(warnings.allSatisfy { $0.metadata[CodeContextTracing.MetadataKey.errorType] != nil })
        }
    }

    // MARK: - Folders, lost events and the read of the disk at the flush

    /// The paths of all the `indexed_files` rows.
    /// - Parameter store: The index store to read.
    /// - Returns: The path of each row.
    private static func indexedFilePaths(in store: Store) async throws -> Set<String> {
        try await store.read { db in
            Set(try String.fetchAll(db, sql: "SELECT \(Schema.IndexedFiles.filePath) FROM \(Schema.IndexedFiles.table)"))
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aChangedPathBelowAFolderWithNoPermissionKeepsItsRow() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "locked/a.rs", in: root)
            try await store.markDirty(filePath: "locked/a.rs", contentHash: Data([1]), fileSize: 1)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            let folderURL = root.appendingPathComponent("locked")
            try await withPermissions(noAccessPermissions, at: folderURL, restoringTo: restoredDirectoryPermissions) {
                await eventSource.emit(RawFileEvent(url: folderURL.appendingPathComponent("a.rs"), kind: .changed))
                await Self.flushOneWindow(watcher: watcher, clock: clock)
            }

            #expect(try await Self.indexedFilePaths(in: store) == ["locked/a.rs"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aFolderMovedIntoTheRootGetsARowForEachFileBelowIt() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "moved/a.rs", in: root)
            try write("x = 1\n", to: "moved/inner/b.py", in: root)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("moved"), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(Set(try await store.drainTsDirty()) == ["moved/a.rs", "moved/inner/b.py"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aFolderMovedOutOfTheRootRemovesTheRowOfEachFileBelowItOnly() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            for path in ["moved/a.rs", "moved/inner/b.py", "moved.rs", "moved-other/c.rs"] {
                try await store.markDirty(filePath: path, contentHash: Data([1]), fileSize: 1)
            }

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("moved"), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await Self.indexedFilePaths(in: store) == ["moved.rs", "moved-other/c.rs"])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aFolderEventLeavesAnUnchangedFileBelowItIndexed() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn a() {}", to: "kept/a.rs", in: root)
            _ = try await Reconciler.reconcile(store: store, rootDirectory: root)
            try await store.markIndexed(filePath: "kept/a.rs", layer: .treeSitter)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root.appendingPathComponent("kept"), kind: .changed))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await store.drainTsDirty().isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anEventsLostEventComparesEachFileOfTheWorkspaceWithTheIndex() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write("fn b() {}", to: "src/b.rs", in: root)
            try await store.markDirty(filePath: "gone.rs", contentHash: Data([1]), fileSize: 1)

            let clock = ManualClock()
            let (watcher, eventSource) = await Self.makeStartedWatcher(store: store, rootDirectory: root, clock: clock)
            await eventSource.emit(RawFileEvent(url: root, kind: .eventsLost))
            await Self.flushOneWindow(watcher: watcher, clock: clock)

            #expect(try await Self.indexedFilePaths(in: store) == ["src/b.rs"])
        }
    }
}
