---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9h62cvjaaf50vk5bdrsrhsp
  text: |-
    Research:
    - `FolderWatchSubscription.stop()` only does `delivery.cancel()`. The delivery task calls `WatchedFolder.stop()` later. `FolderWatcher.watch(_:)` is not cancellable, thus a stop that overtakes it must wait for it to return.
    - FolderWatch: after `WatchedFolder.stop()` returns, `states` does not have the folder. `await task.value` does not return at a cancel, thus the wait needs `CancellableWaiters` (LSP/CancellableWaiters.swift).
    - Callers: `Watcher.start()` (overtaken path), `Watcher.stop()`, `Watcher.deinit`; `Watcher.stopAndWaitForFlush()` <- `CodeContext.performStop` <- `CodeContext.stop` <- `CodeContextManager.close/shutdown`.
    - Conformers: FolderWatchSubscription, and the test fakes Fake/Recording/LateDelivering. IntegrationTests has none.
    - Plan: protocol becomes `func cancel()` + `func stop() async`. `Watcher` also keeps a pending subscription while the source starts, so its wait covers that window too.
  timestamp: 2026-12-10T23:54:27.058165+00:00
- actor: claude-code
  id: 01m9h6j0n59gv4frxc8wdjbyc1
  text: |-
    ### implement — changed
    - Public signature change: `FileEventSubscription` was `func stop()`; it is now `func cancel()` (no wait) and `func stop() async` (returns after the watch ended, or when the caller's task is cancelled). Every conformer must implement both.
    - evidence: Sources: Index/Watcher.swift, Index/PendingFileEventSubscription.swift (new), CodeContext.swift and CodeContextManager.swift (docs), ARCHITECTURE.md. Tests: FileEventSubscriptionStopTests.swift (new), Support/StopSignallingFileEventSource.swift (new), the Fake/Recording/LateDelivering sources, FSEventsFileEventSourceTests.swift.
    - RED: with the new signature and the old behavior, the running-watch, overtaking-watch, context-stop and overtaken-source-start tests failed. The cancelled-caller test passes there (nothing waits), so it was also run against a plain `await delivery.value`, where it failed at the time limit.
    - GREEN: `swift test` 1408 tests in 125 suites passed; `swift test --package-path IntegrationTests --filter SystemFolderWatchers` 4 tests passed. Only the allowed mlx warning. After these runs, one doc comment line was rewrapped.
    - next: /review
  timestamp: 2026-12-11T00:02:58.853094+00:00
position_column: doing
position_ordinal: '8280'
title: '`FileEventSubscription` stop waits until the folder watch has ended'
---
Asked by ACPAgent (foundationmodelsacpagent-76, 2026-12-10): a session close can return while the code context still watches its folder.

## Cause
`FolderWatchSubscription.stop()` (Sources/FoundationModelsCodeContext/Index/Watcher.swift, near line 923) only cancels the delivery task. That task calls `WatchedFolder.stop()` later. So `Watcher.stopAndWaitForFlush()`, `CodeContext.stop()` and `CodeContextManager.shutdown()` can all return while the shared `FolderWatcher` still has the folder.

## Wanted
- The stop of a subscription (the one that `CodeContext.stop()` uses) returns only after the watch has ended: after it returns, the shared `FolderWatcher` has no route for that folder (`FolderWatcher.states` does not have it). This includes a stop that overtakes a `watch(_:)` that is still starting.
- The wait returns when the caller's task is cancelled (it must not hang a cancelled caller).
- `Watcher.deinit` cannot await; it must still end the watch (cancel).
- `FileEventSubscription` is public: if its signature changes, update every conformer (test fakes too) and say the new signature, because consumers need it.
- No time limit with an unsourced number, no sleep or retry loop in tests.

## Acceptance Criteria
- [x] After `stop` returns, the shared watcher has no route for the folder.
- [x] After `CodeContext.stop()` returns, the same holds.
- [x] A cancelled caller of the stop returns.

## Tests
- [x] A test for each criterion, failing before the change. #cross-repo