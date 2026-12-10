---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9fs2c05x1e1f47p33yxphrn
  text: 'Done by ^545x52a (folded into that card, branch late-event-after-stop). `Watcher.stop()` keeps its public sync shape; the new internal `Watcher.stopAndWaitForFlush()` stops and awaits the running flush task, and `CodeContext.performStop()` calls it. The flush looks for the stop before each path (`applyChanges`) and before `nudgeWorkers` (`flushPendingWork`). Seam: `Watcher.setFlushStepHookForTesting(_:)` / `CodeContext.setWatcherFlushStepHookForTesting(_:)`. Tests: `WatcherStopDuringFlushTests` (stop returns after the flush ended; no further path written) and `CodeContextLateEventTests` (`aStopDuringAWatcherFlushReturnsOnlyAfterTheFlushEnded`, `aWatcherFlushThatAStopOvertakesWritesNoStoreAfterTheStopReturned`). Docs updated: no "still ends its batch" caveat remains.'
  timestamp: 2026-12-10T10:48:00.261624+00:00
position_column: done
position_ordinal: ffb580
title: Watcher.stop() waits for (and ends) a flush that already runs, so CodeContext.stop() leaves no watcher store write behind
---
Found while doing ^545x52a (exit-time SIGSEGV, ACPAgent 30w4z4s).

`Watcher.stop()` (Index/Watcher.swift) cancels the debounce timer and drops pending work, but a flush task that already runs continues to the end of its batch (documented: "A flush that runs continues to the end of its batch, but it puts no failed change back"). `CodeContext.performStop()` does not wait for that flush. So after `CodeContext.stop()` / `CodeContextManager.shutdown()` returns, the flush of a large batch (for example a checkout) can still write the store (`Store.markDirty`, `Reconciler.reconcile`, `Store.deleteFiles(atOrBelow:)`) while the host exits. Its final `nudgeWorkers` is harmless (`nudgeIndexPass()` guards `isStarted`).

- [ ] Test first: a Watcher flush that a stop overtakes writes no further path after the stop, and `stop()` returns only after that flush ended. Needs a seam to hold a flush between two paths (no seam today: the flush calls Walker/Store/Reconciler directly).
- [ ] Make `Watcher.stop()` async: mark stopped, cancel the flush task, await it; the flush looks for the stop before each path and before `nudgeWorkers`.
- [ ] Update the doc of `Watcher.stop()`, `CodeContext.stop()`, `CodeContextManager.shutdown()` and the "exit order of the host" section of ARCHITECTURE.md, which now state that such a flush still ends its batch.