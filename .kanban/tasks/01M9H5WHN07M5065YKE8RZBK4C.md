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
- actor: claude-code
  id: 01m9h6x979gp6xttz6yxs963h8
  text: |-
    ### review — findings
    - evidence: `review sha HEAD~1..HEAD` (commit f15f44c); counts: 2 findings, 2 confirmed, 3 refuted, 0 failed. Sources/FoundationModelsCodeContext/Index/Watcher.swift:450, Tests/FoundationModelsCodeContextTests/FSEventsFileEventSourceTests.swift:42
    - next: /implement the 2 open findings; card stays in review
  timestamp: 2026-12-11T00:09:08.073011+00:00
- actor: claude-code
  id: 01m9h6xksejskar28j4r1ad0g3
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 11 files
    - test: green — 1408 unit, 25 integration, lint clean
    - commit: f15f44c (local)
    - review: findings — Sources/FoundationModelsCodeContext/Index/Watcher.swift:450, Tests/FoundationModelsCodeContextTests/FSEventsFileEventSourceTests.swift:42
  timestamp: 2026-12-11T00:09:18.894155+00:00
- actor: claude-code
  id: 01m9h71xm9d3305m6spkwcst18
  text: |-
    Picked up the 2 review findings. Research:
    - Finding 1: `Watcher.stop()` is public, `stopAndWaitForFlush()` is internal. A removal only in `stopAndWaitForFlush()` leaves the growth for a host that restarts with `stop()`. Plan: each cancelled watch gets a stored task that waits for its end and removes it; `stopAndWaitForFlush()` also removes each one that it awaited to the end (not after a cancel of the caller).
    - Finding 2, same cause elsewhere: `RealFSEventsWatcherTests.withLiveWatcher` cleanup calls `watcher.stop()` (no wait) on a real FSEvents watch; `FileEventSubscriptionStopTests.aCancelledCaller...` leaves its watch live when the workspace is removed. Both get an awaited teardown.
  timestamp: 2026-12-11T00:11:40.041926+00:00
- actor: claude-code
  id: 01m9h7fef40pxamp0wnbs4mknm
  text: |-
    ### implement — changed
    - Finding 1: `Watcher` keeps only the cancelled watches that did not end (`cancelledWatches`, by identity). A stored task removes each one at its end, also for a host that only calls the public `stop()`; `stopAndWaitForFlush()` removes each one that it awaited to the end, and keeps it when the caller is cancelled. No public signature change.
    - Finding 2: `firstEvents` awaits `subscription.stop()` in `withAsyncCleanup`. Same cause removed in `RealFSEventsWatcherTests.withLiveWatcher` (now `stopAndWaitForFlush()`) and in the cancelled-caller test of `FileEventSubscriptionStopTests`.
    - Note for tests: a watcher stop now calls the subscription `stop()` two times (removal task and waiter). A test that proves the wait must hold the end of the watch and read both signals; `StopSignallingFileEventSource` has an optional `endGate` for that. Without the hold, the watch can end before the stop under test starts (this failed one run).
    - evidence: `swift test` 1411 tests in 125 suites passed; `swift test --package-path IntegrationTests` 25 tests in 18 suites passed; only the allowed mlx warning; `swift format lint --strict` clean on the 5 changed Swift files. RED: the two removal tests failed before the change; the cancelled-caller guard test fails with the guard removed.
    - files: Sources/FoundationModelsCodeContext/Index/Watcher.swift, Tests/FoundationModelsCodeContextTests/{FSEventsFileEventSourceTests,FileEventSubscriptionStopTests}.swift, Tests/FoundationModelsCodeContextTests/Support/StopSignallingFileEventSource.swift, IntegrationTests/Tests/FoundationModelsCodeContextIntegrationTests/RealFSEventsWatcherTests.swift
    - next: /review (not committed; card stays in doing)
  timestamp: 2026-12-11T00:19:03.268841+00:00
- actor: claude-code
  id: 01m9h7resat0e3mc9f5zabpt0y
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (commit 6d675b6); counts: 0 findings, 0 confirmed, 1 refuted, 0 failed, 7 attempted. 5 files reviewed; 2 `.kanban/` files excluded by .reviewignore. Both prior findings are checked.
    - next: none; card moved to done
  timestamp: 2026-12-11T00:23:58.506201+00:00
- actor: claude-code
  id: 01m9h7rnz4rsp84s3h1wm31wwd
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 5 files
    - test: green — 1411 unit, 25 integration, lint clean
    - commit: 6d675b6
    - review: clean — 0 findings; card is done
  timestamp: 2026-12-11T00:24:05.860603+00:00
position_column: done
position_ordinal: ffbb80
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

## Review Findings (2026-12-10 18:06)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 10 file(s) reviewed, 3 not reviewed.

> 2 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 2 file(s)

> 1 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file

- [x] `Sources/FoundationModelsCodeContext/Index/Watcher.swift:450` `completeness/public-output-contract` — `stop()` appends every cancelled subscription to `cancelledSubscriptions`, but nothing removes an entry once `stopAndWaitForFlush()` has awaited it. A host that restarts a context many times keeps every ended subscription, and each later `stopAndWaitForFlush()` re-awaits the whole history. The list grows without bound and each stop gets slower. The new bookkeeping is complete on the append side but has no cleanup side. After `stopAndWaitForFlush()` has awaited the entries, drop them. Remove only the entries it actually awaited, because more may be appended during the suspension, for example by removing the first N or by identity. Alternatively keep only the subscriptions whose watch has not ended yet.
- [x] `Tests/FoundationModelsCodeContextTests/FSEventsFileEventSourceTests.swift:42` `completeness/invariant-propagation` — The teardown of `firstEvents` calls `subscription.cancel()`, which returns before the FSEvents watch ends. The new contract says `stop()` is the call that waits for the watch to end, and the test helper does not use it. The watch can still run after the helper returns, and the temporary workspace can be removed while it is live. This is plausible, not confirmed: the other new tests in FileEventSubscriptionStopTests.swift use `stop()` to wait for the end. Make the helper's teardown await the end of the watch: run `await subscription.stop()` in a deferred cleanup that the async test body awaits, or close the helper so it returns only after `stop()` completes. Then the temporary workspace is removed only after the watch ended.
