import FolderWatch
import Foundation
import Logging
import Tracing

// MARK: - Raw event model

/// The kind of change a `FileEventSource` observed.
///
/// The kind does not say if a file was made, written or removed. A source
/// cannot know it at the time of the event: the item can change again before
/// the watcher flushes, and a path whose parent folder has no permission looks
/// missing. Thus the watcher reads the disk at its flush.
public enum FileChangeKind: Sendable, Hashable {
    /// Something at the URL changed: a file or a folder was made, written,
    /// moved in or out, or removed. At its flush the watcher marks a file
    /// dirty, compares each file below a folder with the index, and deletes
    /// the rows at and below a path that is not on disk.
    case changed

    /// The source lost events, or it cannot prove that it got each event (for
    /// example before its stream is proven). The watcher compares each file
    /// of the workspace with the index, as the reconcile at the start does.
    case eventsLost
}

/// One raw filesystem change reported by a `FileEventSource`, before
/// `Watcher` debounces and coalesces it.
public struct RawFileEvent: Sendable, Hashable {
    /// The changed file's full filesystem URL.
    public let url: URL

    /// The kind of change observed.
    public let kind: FileChangeKind

    /// Creates a raw filesystem change event.
    ///
    /// - Parameters:
    ///   - url: The changed file's full filesystem URL.
    ///   - kind: The kind of change observed.
    public init(url: URL, kind: FileChangeKind) {
        self.url = url
        self.kind = kind
    }
}

// MARK: - FileEventSource

/// A handle to a live subscription started by
/// `FileEventSource.start(rootDirectory:handler:)`.
///
/// A subscription has two ways to end. `stop()` ends the watch and waits for its end.
/// `cancel()` asks for the end and does not wait, for a caller that cannot wait, for example a
/// `deinit`. Each of them is safe to call more than once, and in each order.
public protocol FileEventSubscription: Sendable {
    /// Asks the watch to end, and returns at once. The watch can still run when this method
    /// returns, and it ends with no further call.
    func cancel()

    /// Ends the watch, as `cancel()`, and returns after the watch ended: the source then holds
    /// no resource of the watch, and calls its handler no more.
    ///
    /// The method also returns when the task of the caller is cancelled. Then the watch can
    /// still run, and it ends with no further call.
    func stop() async
}

/// Abstraction over a live filesystem-change notification stream.
///
/// `Watcher` is generic over this protocol so tests can drive a synthetic
/// event stream (`FakeFileEventSource` in the test target) without touching
/// the real FSEvents API; `FSEventsFileEventSource` is the production
/// implementation.
public protocol FileEventSource: Sendable {
    /// Begins delivering raw filesystem-change events under `rootDirectory`
    /// to `handler`, until the returned subscription's `cancel()` or `stop()` is called.
    ///
    /// - Parameters:
    ///   - rootDirectory: The directory to watch, recursively.
    ///   - handler: Called once per raw event. Declared `async` so a fake
    ///     test source can await full delivery before returning from its
    ///     own synthetic `emit(_:)` call, instead of racing a
    ///     fire-and-forget dispatch.
    /// - Returns: A subscription whose `cancel()` and `stop()` end the watch.
    func start(rootDirectory: URL, handler: @escaping @Sendable (RawFileEvent) async -> Void) -> any FileEventSubscription
}

// MARK: - Watcher

/// Debounced, gitignore-aware bridge from live filesystem change events to
/// `Store`'s dirty-flag bookkeeping.
///
/// Port of the Rust `swissarmyhammer-code-context::watcher::FanoutWatcher`
/// plus the debounced-watch loop in `swissarmyhammer-tools`'s
/// `file_watcher.rs`/`code_context/watcher.rs`, replacing
/// `notify`/`async-watcher` with FSEvents (see `FSEventsFileEventSource`
/// below): every raw event that survives filtering (a file with a known
/// `Languages.all` extension, or a path that can be a folder, and accepted by
/// `PathFilter`, the same filter as the walk) is accumulated into a pending
/// batch of paths. Each new event restarts a `debounceInterval`
/// quiet-window timer — reset-on-each-event, standard debounce semantics.
/// This is a deliberate, spelled-out design choice rather than an inherited
/// one: the Rust reference's `async-watcher` dependency batches events
/// internally without documenting its own coalescing algorithm, so there is
/// no exact behavior to port here.
///
/// When the timer finally elapses with no new events, the whole batch is
/// flushed in one pass, one path at a time. The flush reads the disk at each
/// path, because the event cannot tell what is there now:
/// - A file is marked dirty across all three index layers (`Store.markDirty`),
///   with the hash of its current content.
/// - A folder gets a compare of each file below it with the index
///   (`Reconciler.reconcile(store:rootDirectory:folderPath:filter:)`). A folder
///   that is moved into or out of the tree can give one event for the folder
///   only, and no event for each file in it.
/// - A path that is not on disk loses its row and each row below it
///   (`Store.deleteFiles(atOrBelow:)`): it was a file or a folder. The debug
///   log records it.
/// - A path that the watcher cannot read for another reason (for example a
///   parent folder with no permission) keeps its rows, with a warning. No
///   permission is not the same as missing.
///
/// An `eventsLost` event replaces the batch with one compare of the whole
/// workspace (`Reconciler.reconcile(store:rootDirectory:)`), because the
/// source cannot tell which changes it lost. The flush ends with exactly one
/// call to `nudgeWorkers`, regardless of how many distinct paths were in the
/// batch.
///
/// Each flush runs in its own task, not in the debounce timer task. A new
/// event cancels the timer task, and GRDB stops each write of a cancelled
/// task. Thus a new event during a long flush (for example the flush of a
/// checkout) does not stop that flush. The flushes run one after the other.
/// A stop ends a flush after the change of its current path (a compare of
/// the whole workspace is one step, thus it ends after that compare), and
/// `stopAndWaitForFlush()` waits for that end and for the end of the watch of
/// the event source.
///
/// When a write of a path fails, the watcher logs a warning and puts the
/// change back in the pending batch for the next flush, if no newer event
/// for that path is pending. After `maximumWriteAttempts` failed writes the
/// watcher drops the change. The next reconcile finds that change, because
/// the index still holds the old content hash of the file. A failed compare
/// of the whole workspace goes back in the same way.
///
/// The watcher loads the ignore rules one time, in `start()`, off this actor
/// (see `SharedPathFilter`). It does not read the rule files for each event.
/// It loads the rules again when an event is for a `.gitignore` or `.ignore`
/// file, or for `.git/info/exclude`. The watcher examines each event for these
/// files BEFORE the filter, because the filter ignores `.git/info/exclude`
/// (`.git` is hidden and a hard skip). The event after the load uses the new
/// rules. An event that is already in the pending batch keeps its place; the
/// next reconcile removes the row of a path that the new rules ignore.
public actor Watcher {
    /// The label of the dispatch queue that calls `FileEventSource.start(rootDirectory:handler:)`.
    /// It starts with the label of the watcher logger, thus it starts with the module prefix.
    static let eventSourceStartQueueLabel = CodeContextTracing.LoggerLabel.watcher + ".start"

    private let store: Store
    private let rootDirectory: URL
    private let eventSource: any FileEventSource
    private let clock: any Clock<Duration>
    private let debounceInterval: Duration
    private let nudgeWorkers: @Sendable () async -> Void
    private let allowedExtensions: Set<String>

    /// The path filter of the workspace. `start()` loads its rules, and an
    /// event for a rule file loads them again.
    private let pathFilter: SharedPathFilter

    /// The tracer of the span of each flush. `nil` reads the bootstrapped tracer at the time of
    /// each flush.
    private let tracer: (any Tracer)?

    /// The serial queue that calls `FileEventSource.start(rootDirectory:handler:)`.
    ///
    /// The call is synchronous, and a source that a host gives can block in it (a source that
    /// starts an FSEvents stream itself waits for fseventsd, which registers the streams of the
    /// whole machine one at a time). `FSEventsFileEventSource` returns at once: its
    /// `FolderWatcher` starts the stream off the cooperative pool. On this queue a slow start
    /// blocks a dispatch thread, not a thread of the Swift cooperative pool.
    private let eventSourceStartQueue = DispatchQueue(label: Watcher.eventSourceStartQueueLabel)

    /// The state of the subscription to `eventSource`.
    private enum SubscriptionState {
        /// No subscription: before `start()`, and after `stop()`.
        case idle

        /// A `start()` call waits for `eventSource` to start. The payload stands for the
        /// subscription that the source did not return yet.
        case starting(PendingFileEventSubscription)

        /// The subscription delivers events.
        case running(any FileEventSubscription)

        /// The subscription of the `.running` state, or `nil` in each other state.
        var runningSubscription: (any FileEventSubscription)? {
            guard case .running(let subscription) = self else {
                return nil
            }
            return subscription
        }

        /// The subscription that a stop must end: the pending one of `.starting`, the one of
        /// `.running`, or `nil` for `.idle`.
        var subscriptionToEnd: (any FileEventSubscription)? {
            switch self {
            case .idle:
                nil
            case .starting(let pending):
                pending
            case .running(let subscription):
                subscription
            }
        }
    }

    /// The state of the subscription to `eventSource`.
    private var subscriptionState = SubscriptionState.idle

    /// `true` from the begin of `start()` until `stop()`: the watcher takes the events of its
    /// source. A source can deliver an event before its start returns, thus `.starting` takes
    /// events too.
    private var isTakingEvents: Bool {
        if case .idle = subscriptionState {
            return false
        }
        return true
    }

    /// The identity of one entry of `cancelledWatches`.
    private struct CancelledWatchID: Hashable {
        private let uuid = UUID()
    }

    /// A watch that `stop()` cancelled and that did not end yet.
    private struct CancelledWatch {
        /// The cancelled subscription of the watch.
        let subscription: any FileEventSubscription

        /// Waits for the end of the watch, then removes the entry of the watch.
        let removal: Task<Void, Never>
    }

    /// Each watch that `stop()` cancelled and that did not end yet. A watch can still run after
    /// its cancel, thus `stopAndWaitForFlush()` waits for each of them, also for one of an
    /// earlier `stop()`. An ended watch leaves this table, thus a watcher that starts and stops
    /// many times keeps no history.
    private var cancelledWatches: [CancelledWatchID: CancelledWatch] = [:]

    /// The maximum number of writes of one change. After this number of
    /// failed writes, the watcher drops the change.
    static let maximumWriteAttempts = 3

    /// The work that waits for the next flush.
    private enum PendingWork {
        /// The changed paths, relative to the root: files, folders, or paths
        /// that are not on disk any more.
        case paths(Set<String>)

        /// One compare of each file of the workspace. It covers each changed
        /// path too.
        case wholeTree

        /// No work.
        static let none = PendingWork.paths([])

        /// The number of paths, or 1 for the compare of the whole workspace.
        var count: Int {
            switch self {
            case .paths(let paths):
                paths.count
            case .wholeTree:
                1
            }
        }

        /// Whether the next flush has work that covers `relativePath`.
        /// - Parameter relativePath: A path relative to the root.
        /// - Returns: `true` when the path is pending, or a compare of the
        ///   whole workspace is pending.
        func covers(_ relativePath: String) -> Bool {
            switch self {
            case .paths(let paths):
                paths.contains(relativePath)
            case .wholeTree:
                true
            }
        }

        /// Adds a changed path. A pending compare of the whole workspace
        /// already covers it.
        /// - Parameter relativePath: A path relative to the root.
        mutating func insert(_ relativePath: String) {
            guard case .paths(var paths) = self else {
                return
            }
            paths.insert(relativePath)
            self = .paths(paths)
        }
    }

    /// The work for the next flush.
    private var pendingWork = PendingWork.none

    /// The number of failed writes of each pending change that a failed
    /// write put back in `pendingWork`. A new event for a path removes its
    /// count.
    private var failedWriteCounts: [String: Int] = [:]

    /// The number of failed compares of the whole workspace that a failure put
    /// back in `pendingWork`. A new `eventsLost` event sets it to zero.
    private var failedTreeCompareCount = 0

    private var debounceTask: Task<Void, Never>?

    /// The task of the last flush. A new event does not cancel it.
    private var flushTask: Task<Void, Never>?

    /// Test-only seam: a flush calls this hook before the change of each path of its batch. A
    /// test holds a flush in the middle of its batch with it. `nil` in production.
    private var flushStepHookForTesting: (@Sendable () async -> Void)?

    /// Creates a watcher for `rootDirectory`, not yet started.
    ///
    /// - Parameters:
    ///   - store: The workspace's index store to mark dirty or delete into.
    ///   - rootDirectory: The workspace root to watch, recursively.
    ///   - eventSource: The raw event source to watch with. It has no
    ///     default: the host gives `FSEventsFileEventSource(watcher:)` with its
    ///     one `FolderWatcher`, and tests inject a fake.
    ///   - clock: The clock used to schedule the debounce window. Defaults
    ///     to `ContinuousClock()`; tests inject a `ManualClock`.
    ///   - debounceInterval: How long a path must go quiet before its batch
    ///     is flushed. Defaults to one second.
    ///   - tracer: The tracer of the span of each flush. Defaults to `nil`,
    ///     which reads the bootstrapped tracer at the time of each flush.
    ///   - nudgeWorkers: Called once after each non-empty flush, so the
    ///     caller can wake its indexing workers to drain the newly dirtied
    ///     files.
    public init(
        store: Store,
        rootDirectory: URL,
        eventSource: any FileEventSource,
        clock: any Clock<Duration> = ContinuousClock(),
        debounceInterval: Duration = .seconds(1),
        tracer: (any Tracer)? = nil,
        nudgeWorkers: @escaping @Sendable () async -> Void
    ) {
        self.init(
            store: store,
            rootDirectory: rootDirectory,
            pathFilter: SharedPathFilter(rootDirectory: rootDirectory),
            eventSource: eventSource,
            clock: clock,
            debounceInterval: debounceInterval,
            tracer: tracer,
            nudgeWorkers: nudgeWorkers
        )
    }

    /// Creates a watcher for `rootDirectory` that uses the path filter
    /// instance of the workspace, not yet started.
    ///
    /// `CodeContext` calls this form, thus the watcher and the other users of
    /// the filter share one instance, and a rule change reaches each of them.
    ///
    /// - Parameters:
    ///   - store: The workspace's index store to mark dirty or delete into.
    ///   - rootDirectory: The workspace root to watch, recursively.
    ///   - pathFilter: The path filter instance of the workspace.
    ///   - eventSource: The raw event source to watch with.
    ///   - clock: The clock used to schedule the debounce window.
    ///   - debounceInterval: How long a path must go quiet before its batch
    ///     is flushed.
    ///   - tracer: The tracer of the span of each flush, or `nil` for the
    ///     bootstrapped tracer at the time of each flush.
    ///   - nudgeWorkers: Called once after each non-empty flush.
    init(
        store: Store,
        rootDirectory: URL,
        pathFilter: SharedPathFilter,
        eventSource: any FileEventSource,
        clock: any Clock<Duration>,
        debounceInterval: Duration,
        tracer: (any Tracer)?,
        nudgeWorkers: @escaping @Sendable () async -> Void
    ) {
        self.store = store
        self.rootDirectory = rootDirectory
        self.pathFilter = pathFilter
        self.eventSource = eventSource
        self.clock = clock
        self.debounceInterval = debounceInterval
        self.nudgeWorkers = nudgeWorkers
        self.tracer = tracer
        allowedExtensions = Set(Languages.all.flatMap { languageModule in languageModule.fileExtensions.map { $0.lowercased() } })
    }

    /// Starts watching, if not already started.
    ///
    /// The method first loads the ignore rules off this actor (see
    /// `SharedPathFilter.reload()`). When the load fails, the watcher still
    /// starts, with only the hidden-path and hard-skip rules.
    ///
    /// The method calls `FileEventSource.start(rootDirectory:handler:)` on
    /// `eventSourceStartQueue` and waits for it. Thus a slow start does not
    /// block a thread of the Swift cooperative pool.
    ///
    /// Safe to call more than once; a call while the watcher starts or
    /// watches is a no-op. When `stop()` runs before the source returns, this
    /// method cancels the subscription that the source returns.
    public func start() async {
        guard case .idle = subscriptionState else {
            return
        }
        let pending = PendingFileEventSubscription()
        subscriptionState = .starting(pending)

        await pathFilter.reload()
        let subscription = await startEventSource()
        pending.arrive(subscription)

        // A `stop()` during the waits changed the state, and a later `start()` has its own
        // pending subscription. `arrive(_:)` then cancelled this subscription.
        guard case .starting(let current) = subscriptionState, current === pending else {
            return
        }
        subscriptionState = .running(subscription)
    }

    /// Calls `FileEventSource.start(rootDirectory:handler:)` on
    /// `eventSourceStartQueue`, and waits for the subscription.
    ///
    /// - Returns: The subscription that the source returns.
    private func startEventSource() async -> any FileEventSubscription {
        let source = eventSource
        let directory = rootDirectory
        let handler: @Sendable (RawFileEvent) async -> Void = { [weak self] event in
            await self?.handleRawEvent(event)
        }
        return await withCheckedContinuation { continuation in
            eventSourceStartQueue.async {
                continuation.resume(returning: source.start(rootDirectory: directory, handler: handler))
            }
        }
    }

    /// Stops watching and discards any not-yet-flushed pending batch.
    ///
    /// After this call the watcher ignores each event, also an event that the
    /// source delivers after the stop of its subscription. Thus no debounce
    /// timer and no flush starts after the stop.
    ///
    /// A flush that runs ends after the change of its current path (or after
    /// its compare of the whole workspace): it changes no further path, puts no failed change back, and does not call
    /// `nudgeWorkers`. The method cancels the subscription to the event source.
    /// It does not wait for the end of that flush or of that watch;
    /// `stopAndWaitForFlush()` does.
    ///
    /// Safe to call more than once, and safe to call without a prior
    /// `start()`. A call while `start()` waits for the source cancels the
    /// subscription that the source returns.
    public func stop() {
        if let subscription = subscriptionState.subscriptionToEnd {
            cancelWatch(of: subscription)
        }
        subscriptionState = .idle
        debounceTask?.cancel()
        debounceTask = nil
        pendingWork = .none
        failedWriteCounts.removeAll()
        failedTreeCompareCount = 0
    }

    /// Cancels `subscription`, and keeps it in `cancelledWatches` until its watch ended.
    /// - Parameter subscription: The subscription that a stop ends.
    private func cancelWatch(of subscription: any FileEventSubscription) {
        subscription.cancel()
        let id = CancelledWatchID()
        // No code cancels this task, thus `stop()` returns only at the end of the watch.
        let removal = Task { [weak self] in
            await subscription.stop()
            await self?.removeCancelledWatch(id)
        }
        cancelledWatches[id] = CancelledWatch(subscription: subscription, removal: removal)
    }

    /// Removes the entry of an ended watch. Does nothing when the entry is not there any more.
    /// - Parameter id: The identity of the entry.
    private func removeCancelledWatch(_ id: CancelledWatchID) {
        cancelledWatches[id] = nil
    }

    /// Stops watching, as `stop()`, and then waits until the watch of the event source ended
    /// (see `FileEventSubscription.stop()`), and until the flush that runs, if one runs, ends.
    ///
    /// The wait for the watch also covers a `start()` that still waits for the source. It ends
    /// when the task of the caller is cancelled. The wait for the flush does not, thus no store
    /// write of the watcher runs after this method returns.
    ///
    /// A flush that the stop overtakes changes no further path of its batch and does not call
    /// `nudgeWorkers` (see `flushPendingWork()`), thus the wait ends after at most the change of
    /// one path, or after the compare of the whole workspace that runs. `CodeContext.stop()` calls
    /// this method.
    func stopAndWaitForFlush() async {
        stop()
        // The loop reads a copy of the table: a `stop()` during a wait can add an entry.
        for (id, watch) in cancelledWatches {
            await watch.subscription.stop()
            // A cancel of the caller ends the wait before the end of the watch, thus the entry
            // stays for a later call.
            if !Task.isCancelled {
                removeCancelledWatch(id)
            }
        }
        await flushTask?.value
    }

    deinit {
        subscriptionState.subscriptionToEnd?.cancel()
        debounceTask?.cancel()
    }

    // MARK: - Event handling

    /// Adds one raw event to the pending work when the filter accepts it.
    ///
    /// The method first examines the raw path for a rule file change, and
    /// loads the rules again for that change. Then it filters the event with
    /// the current rules.
    ///
    /// A stopped watcher ignores the event: a source can deliver an event
    /// after its subscription stopped (FSEvents can deliver a late batch
    /// while a process exits), and that event must start no work. The method
    /// looks again after its waits, because `stop()` can run during them.
    /// - Parameter event: The raw event.
    private func handleRawEvent(_ event: RawFileEvent) async {
        guard isTakingEvents else {
            return
        }
        var filter = await pathFilter.filter
        if filter.isRuleFileChange(event.url) {
            await pathFilter.reload()
            filter = await pathFilter.filter
        }
        guard isTakingEvents else {
            return
        }
        switch event.kind {
        case .eventsLost:
            pendingWork = .wholeTree
            failedTreeCompareCount = 0
        case .changed:
            guard let relativePath = acceptedRelativePath(for: event.url, filter: filter) else {
                return
            }
            pendingWork.insert(relativePath)
            failedWriteCounts[relativePath] = nil
        }
        restartDebounceTimer()
    }

    /// Cancels any in-flight debounce timer and starts a fresh one, so a
    /// path that keeps changing never flushes until it goes quiet for a
    /// full `debounceInterval`.
    private func restartDebounceTimer() {
        debounceTask?.cancel()
        let interval = debounceInterval
        let debounceClock = clock
        debounceTask = Task { [weak self] in
            do {
                try await debounceClock.sleep(for: interval)
            } catch {
                // Cancelled by a newer event restarting the timer, or by
                // `stop()` — either way, this cycle never flushes.
                return
            }
            await self?.startFlush()
        }
    }

    /// Starts a flush of the pending batch in a new task, which runs after
    /// the flush before it is complete.
    ///
    /// The flush does not run in `debounceTask`: a new event cancels
    /// `debounceTask`, and GRDB stops each write of a cancelled task. A new
    /// unstructured task does not get the cancellation of the task that
    /// makes it.
    private func startFlush() {
        let previousFlush = flushTask
        flushTask = Task { [weak self] in
            await previousFlush?.value
            await self?.flushPendingWork()
        }
    }

    /// Applies the current pending work, then nudges the indexing workers
    /// exactly once.
    ///
    /// The flush runs in one `CodeContextTracing.SpanName.watcherBatch`
    /// span, which holds the count of paths in the batch (1 for a compare of
    /// the whole workspace). It never holds a path. The flush is short, thus
    /// it writes no "enter" log record.
    ///
    /// Work whose write fails goes back in the pending work (see
    /// `retryLater(relativePath:)` and `retryTreeCompareLater()`), and the
    /// flush then starts the debounce timer one time.
    ///
    /// A stop during the flush ends it: the flush changes no further path of
    /// its batch, and it does not call `nudgeWorkers`.
    private func flushPendingWork() async {
        let work = pendingWork
        guard work.count > 0 else {
            return
        }
        pendingWork = .none

        await CodeContextTracing.tracer(explicit: tracer).withSpan(CodeContextTracing.SpanName.watcherBatch) { span in
            span.attributes[CodeContextTracing.AttributeKey.watcherBatchSize] = work.count
            let isAnyPutBack: Bool
            switch work {
            case .paths(let paths):
                isAnyPutBack = await applyChanges(relativePaths: paths)
            case .wholeTree:
                isAnyPutBack = await compareWholeTree() ? false : retryTreeCompareLater()
            }
            guard isTakingEvents else {
                return
            }
            if isAnyPutBack {
                restartDebounceTimer()
            }
            await nudgeWorkers()
        }
    }

    /// Applies the change of each path of a batch.
    /// - Parameter relativePaths: The changed paths, relative to the root.
    /// - Returns: `true` when a failed write put a path back in the pending
    ///   work.
    private func applyChanges(relativePaths: Set<String>) async -> Bool {
        var isAnyPutBack = false
        for relativePath in relativePaths {
            await flushStepHookForTesting?()
            guard isTakingEvents else {
                break
            }
            if await applyChange(relativePath: relativePath) {
                failedWriteCounts[relativePath] = nil
            } else if retryLater(relativePath: relativePath) {
                isAnyPutBack = true
            }
        }
        return isAnyPutBack
    }

    /// Puts a change whose write failed back in the pending work, for the
    /// next flush.
    ///
    /// The method does not put the change back when the watcher is stopped,
    /// when newer pending work covers the path, or when the change has had
    /// `maximumWriteAttempts` failed writes.
    ///
    /// - Parameter relativePath: The path, relative to the root directory.
    /// - Returns: `true` when the change is back in the pending work.
    private func retryLater(relativePath: String) -> Bool {
        guard subscriptionState.runningSubscription != nil, !pendingWork.covers(relativePath) else {
            return false
        }
        let failedWrites = (failedWriteCounts[relativePath] ?? 0) + 1
        guard failedWrites < Self.maximumWriteAttempts else {
            failedWriteCounts[relativePath] = nil
            return false
        }
        failedWriteCounts[relativePath] = failedWrites
        pendingWork.insert(relativePath)
        return true
    }

    /// Puts a compare of the whole workspace that failed back in the pending
    /// work, for the next flush, with the same limits as
    /// `retryLater(relativePath:)`.
    /// - Returns: `true` when the compare is back in the pending work.
    private func retryTreeCompareLater() -> Bool {
        guard subscriptionState.runningSubscription != nil else {
            return false
        }
        if case .wholeTree = pendingWork {
            return false
        }
        failedTreeCompareCount += 1
        guard failedTreeCompareCount < Self.maximumWriteAttempts else {
            failedTreeCompareCount = 0
            return false
        }
        pendingWork = .wholeTree
        return true
    }

    /// Applies the change of one path, by what the disk holds at the path
    /// now: a file is marked dirty, a folder gets a compare of each file
    /// below it, and a path that is not on disk loses its rows.
    ///
    /// - Parameter relativePath: The path, relative to the root directory.
    /// - Returns: `false` when the write to the store failed, else `true`. A
    ///   path that the watcher cannot read is not a failed write.
    private func applyChange(relativePath: String) async -> Bool {
        let url = rootDirectory.appendingPathComponent(relativePath)
        let entryType: Walker.EntryType
        do {
            entryType = try Walker.entryType(at: url)
        } catch {
            return await skipUnreadPath(relativePath: relativePath, error: error)
        }
        guard entryType.isDirectory, !entryType.isSymbolicLink else {
            return await markFileDirty(relativePath: relativePath, fileURL: url)
        }
        return await compareFolder(relativePath: relativePath)
    }

    /// Marks one changed file dirty across all layers, with the hash of its
    /// current content. A file whose extension no language knows is not
    /// indexed, thus the method skips it.
    /// - Parameters:
    ///   - relativePath: The path of the file, relative to the root directory.
    ///   - fileURL: The URL of the file.
    /// - Returns: `false` when the write to the store failed, else `true`.
    private func markFileDirty(relativePath: String, fileURL: URL) async -> Bool {
        guard allowedExtensions.contains(Languages.normalizedFileExtension(of: fileURL)) else {
            return true
        }
        let hashed: HashedFile
        do {
            hashed = try Walker.hashFile(at: fileURL, relativePath: relativePath)
        } catch {
            return await skipUnreadPath(relativePath: relativePath, error: error)
        }
        do {
            try await store.markDirty(filePath: hashed.relativePath, contentHash: hashed.contentHash, fileSize: hashed.fileSize)
            return true
        } catch {
            Log.watcher.warning(
                "the watcher could not mark a changed file dirty",
                metadata: Self.failureMetadata(relativePath: relativePath, error: error)
            )
            return false
        }
    }

    /// Compares each file below one changed folder with the index.
    /// - Parameter relativePath: The path of the folder, relative to the root
    ///   directory.
    /// - Returns: `false` when the compare failed, else `true`.
    private func compareFolder(relativePath: String) async -> Bool {
        let filter = await pathFilter.filter
        do {
            _ = try await Reconciler.reconcile(store: store, rootDirectory: rootDirectory, folderPath: relativePath, filter: filter)
            return true
        } catch {
            Log.watcher.warning(
                "the watcher could not compare a changed folder with the index",
                metadata: Self.failureMetadata(relativePath: relativePath, error: error)
            )
            return false
        }
    }

    /// Compares each file of the workspace with the index, after the source
    /// lost events.
    /// - Returns: `false` when the compare failed, else `true`.
    private func compareWholeTree() async -> Bool {
        do {
            _ = try await Reconciler.reconcile(store: store, rootDirectory: rootDirectory)
            return true
        } catch {
            Log.watcher.warning(
                "the watcher could not compare the workspace with the index after lost events",
                metadata: Log.errorDetail(of: error)
            )
            return false
        }
    }

    /// Deletes the `indexed_files` rows at and below one path, with their
    /// chunks, symbols and edges.
    /// - Parameter relativePath: The path of a file or a folder, relative to
    ///   the root directory.
    /// - Returns: `false` when the delete failed, else `true`.
    private func deleteRows(atOrBelow relativePath: String) async -> Bool {
        do {
            try await store.deleteFiles(atOrBelow: relativePath)
            return true
        } catch {
            Log.watcher.warning(
                "the watcher could not delete a removed file from the index",
                metadata: Self.failureMetadata(relativePath: relativePath, error: error)
            )
            return false
        }
    }

    /// Handles a changed path whose read failed, with the log level of the
    /// reason (see `SourceText.isMissingFile(_:)`).
    ///
    /// No item at the path is not an error: a file or a folder was removed or
    /// moved away, or an agent wrote a scratch file and deleted it again
    /// inside the debounce window. The watcher logs it at the debug level and
    /// deletes the rows at and below the path. Each other read failure (for
    /// example no permission for a parent folder) is a warning with the type
    /// name of the error, and the path keeps its rows for a later event or
    /// reconcile.
    /// - Parameters:
    ///   - relativePath: The path, relative to the root directory.
    ///   - error: The error of the read.
    /// - Returns: `false` when the delete of a gone path failed, else `true`.
    private func skipUnreadPath(relativePath: String, error: any Error) async -> Bool {
        guard SourceText.isMissingFile(error) else {
            Log.watcher.warning(
                "the watcher cannot read a changed file and skips it in this flush",
                metadata: Self.failureMetadata(relativePath: relativePath, error: error)
            )
            return true
        }
        Log.watcher.debug(
            "the watcher finds no file at a changed path and removes the file from the index",
            metadata: [CodeContextTracing.MetadataKey.filePath: .string(relativePath)]
        )
        return await deleteRows(atOrBelow: relativePath)
    }

    /// Gives the log metadata of a watcher record about a failure for one file.
    /// - Parameters:
    ///   - relativePath: The path of the file, relative to the root directory.
    ///   - error: The error of the failure. The metadata holds only the names
    ///     and the code of `Log.errorDetail(of:)`, never the description.
    /// - Returns: The file path, the error type name, and the error case name
    ///   and the SQLite result code when the error has them.
    private static func failureMetadata(relativePath: String, error: any Error) -> Logger.Metadata {
        var metadata = Log.errorDetail(of: error)
        metadata[CodeContextTracing.MetadataKey.filePath] = .string(relativePath)
        return metadata
    }

    // MARK: - Filtering

    /// Returns `url`'s workspace-relative path if it should be tracked, or
    /// `nil` otherwise.
    ///
    /// A path with a known `Languages.all` extension is a file: the filter
    /// examines it as a file. Each other path can be a folder (also a folder
    /// that is not on disk any more), thus the filter examines it as a
    /// folder; only a file that is on disk now, with an extension that no
    /// language knows, is dropped at once. The key is
    /// `WorkspaceRoot.relativePath(of:)`, the same key as the walk gives.
    /// - Parameters:
    ///   - url: The URL of the raw event.
    ///   - filter: The current path filter.
    /// - Returns: The row key of the path, or `nil` when the watcher ignores it.
    private func acceptedRelativePath(for url: URL, filter: PathFilter) -> String? {
        if allowedExtensions.contains(Languages.normalizedFileExtension(of: url)) {
            return filter.acceptedRelativePath(of: url, isDirectory: false)
        }
        guard !Self.isFileOnDisk(url) else {
            return nil
        }
        return filter.acceptedRelativePath(of: url, isDirectory: true)
    }

    /// Whether a file that is not a folder is at `url` now.
    /// - Parameter url: The URL of a raw event.
    /// - Returns: `true` for a file; `false` for a folder, or when the type
    ///   cannot be read (for example no item at the URL).
    private static func isFileOnDisk(_ url: URL) -> Bool {
        guard let entryType = try? Walker.entryType(at: url) else {
            return false
        }
        return !entryType.isDirectory
    }

    // MARK: - Testing

    /// Test-only synchronization hook: awaits completion of the currently
    /// in-flight debounce timer, and then of the flush that it started, if
    /// any.
    ///
    /// A `ManualClock`-driven test calls this right after
    /// `clock.advance(by:)` so it observes the flush's fully-applied state
    /// instead of racing its async work.
    func waitForQuiescence() async {
        await debounceTask?.value
        await flushTask?.value
    }

    /// Test-only: installs (or clears) `flushStepHookForTesting`.
    /// - Parameter hook: Called before the change of each path of a flush, or `nil` for no hook.
    func setFlushStepHookForTesting(_ hook: (@Sendable () async -> Void)?) {
        flushStepHookForTesting = hook
    }

    /// Test-only: the number of cancelled watches that the watcher still holds.
    var cancelledWatchCount: Int {
        cancelledWatches.count
    }

    /// Test-only: waits until each cancelled watch ended and the watcher removed it.
    func waitForCancelledWatchRemovals() async {
        for watch in cancelledWatches.values {
            await watch.removal.value
        }
    }

    /// Test-only: the number of paths in the pending work, or 1 for a pending
    /// compare of the whole workspace.
    var pendingEventCount: Int {
        pendingWork.count
    }
}

// MARK: - FSEventsFileEventSource

/// Production `FileEventSource`: it watches the root through a `FolderWatcher`
/// of the FolderWatch package, which owns the FSEvents stream.
///
/// The `FolderWatcher` gives the changed paths of each group of events, also
/// the paths of folders, and tells when the receiver must compare each file
/// (`FolderCompareReason`): FSEvents lost events, the stream is proven only now
/// (a change before the proof can be lost), the system refused the marker, or
/// the root appeared. This source gives a `.changed` event for each path, and
/// one `.eventsLost` event for a batch with a compare reason.
///
/// A process has one `FolderWatcher`, and the host makes it, because each
/// watcher has its own FSEvents stream and fseventsd can refuse a stream when
/// there are too many. This package makes no `FolderWatcher`: the host gives
/// its one watcher to `init(watcher:)`, and a test gives its own.
public final class FSEventsFileEventSource: FileEventSource {
    /// The watcher of the root.
    private let watcher: FolderWatcher

    /// Gives the logger of the source. The source reads it at each log call (see `Log`).
    private let logger: @Sendable () -> Logger

    /// Creates a source that watches through `watcher`.
    /// - Parameter watcher: The one `FolderWatcher` of the process, which the
    ///   host makes, or the watcher of a test. It has no default: this package
    ///   makes no `FolderWatcher`.
    public convenience init(watcher: FolderWatcher) {
        self.init(watcher: watcher, logger: { Log.watcher })
    }

    /// Creates a source that writes its log records to `logger`.
    /// - Parameters:
    ///   - watcher: The watcher of the root.
    ///   - logger: Gives the logger. A test gives a logger that keeps the records of this source only.
    init(watcher: FolderWatcher, logger: @escaping @Sendable () -> Logger) {
        self.watcher = watcher
        self.logger = logger
    }

    /// Starts to watch `rootDirectory` and each folder in it.
    ///
    /// The watch starts in a new task, because `FolderWatcher.watch(_:)` is
    /// asynchronous. When the watch cannot start, the source logs an error
    /// and gives no event. A cancel or a stop of the subscription during the
    /// start is not such a failure: the source then logs nothing.
    /// - Parameters:
    ///   - rootDirectory: The directory to watch, recursively.
    ///   - handler: Gets each event, in the order of the batches.
    /// - Returns: A subscription whose `stop()` returns after the `FolderWatcher`
    ///   has no route for the watch.
    public func start(
        rootDirectory: URL,
        handler: @escaping @Sendable (RawFileEvent) async -> Void
    ) -> any FileEventSubscription {
        let (watcher, logger) = (watcher, logger)
        let watchEnd = CancellableWaiters(false) { hasEnded in hasEnded }
        let delivery = Task {
            await Self.deliverChanges(of: rootDirectory, watcher: watcher, to: handler, logger: logger)
            watchEnd.update { hasEnded in hasEnded = true }
        }
        return FolderWatchSubscription(delivery: delivery, watchEnd: watchEnd)
    }

    /// Watches `rootDirectory` and gives the events of each batch to
    /// `handler`, until the task is cancelled. Then it stops the watch.
    /// - Parameters:
    ///   - rootDirectory: The directory to watch.
    ///   - watcher: The watcher of the process.
    ///   - handler: Gets each event.
    ///   - logger: Gives the logger of the source.
    private static func deliverChanges(
        of rootDirectory: URL,
        watcher: FolderWatcher,
        to handler: @Sendable (RawFileEvent) async -> Void,
        logger: @Sendable () -> Logger
    ) async {
        let watched: WatchedFolder
        do {
            watched = try await watcher.watch(rootDirectory)
        } catch FolderWatchError.cancelled {
            // The subscription cancelled this task during the start. No folder is watched.
            return
        } catch {
            logger().error("the watcher cannot start to watch the root directory", metadata: Log.errorDetail(of: error))
            return
        }
        for await batch in watched.changes {
            for event in events(of: batch, rootDirectory: rootDirectory) {
                await handler(event)
            }
        }
        await watched.stop()
    }

    /// Gives the events of one batch of a `FolderWatcher`.
    /// - Parameters:
    ///   - batch: The batch.
    ///   - rootDirectory: The watched root.
    /// - Returns: One `.eventsLost` event of the root when the batch has a
    ///   compare reason, else one `.changed` event for each path.
    static func events(of batch: FolderChanges, rootDirectory: URL) -> [RawFileEvent] {
        guard batch.compareReason == nil else {
            return [RawFileEvent(url: rootDirectory, kind: .eventsLost)]
        }
        return batch.paths.map { RawFileEvent(url: $0, kind: .changed) }
    }
}

/// The subscription of an `FSEventsFileEventSource`: `cancel()` cancels the
/// task that delivers the events, and that task stops the watch.
///
/// A cancel ends a `FolderWatcher.watch(_:)` call that still starts: the call
/// throws `FolderWatchError.cancelled`, and no folder is watched. A watch that
/// runs ends after the handler returns from the event that it has.
private struct FolderWatchSubscription: FileEventSubscription {
    /// The task that watches the root and delivers the events.
    let delivery: Task<Void, Never>

    /// `true` after `delivery` stopped the watch, or could not start it. A
    /// plain `await delivery.value` does not return at a cancel of the caller,
    /// thus `stop()` waits here.
    let watchEnd: CancellableWaiters<Bool>

    func cancel() {
        delivery.cancel()
    }

    func stop() async {
        cancel()
        await watchEnd.wait()
    }
}
