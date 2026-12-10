---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9g00dvmds4zwx7nrdkf8nay
  text: |-
    Research: the failing test's workspace has no Cargo.toml, so ProjectDetection finds no project, `serverSpecs` is empty and `lspIndexTasks` is empty — no LSPIndexWorker runs. The only writer of `lsp_indexed` there is `markUncoveredLspFilesDone()` inside an index pass (CodeContext.runOneIndexPass). So the late write is an INDEX PASS, not an LSP batch.

    Hole found in performStop: it does `indexLoopTask.cancel(); await cancelIndexPasses(); await indexLoopTask.value`. While it awaits the loop, the loop can still call `requestIndexPassAndWait()` -> `requestIndexPass()`, which has no stop guard and creates a NEW `indexPassTask`; the waiter then throws CancellationError at once (loop task cancelled), the loop ends, and performStop goes on without cancelling/awaiting that new pass task. Trigger in the flaky test: ManualClock.advance(1 s) also wakes the index loop (idle sleep 300 ms); stop cancels the loop during `hasIndexPassWork()`'s store read, the read throws, `hasIndexPassWork` returns `true` on error, and the loop requests a pass. Under load the 100 ms window let the held flush run markDirty before watcher.stop (ts=0,lsp=0); the leftover pass then parsed (ts=1) before stop returned and ran markUncoveredLspFilesDone (lsp=1) after — exactly the observed statuses. `rebuildIndex(layer:)` during the later awaits of stop has the same hole.
  timestamp: 2026-12-10T12:49:16.660346+00:00
- actor: claude-code
  id: 01m9g0d6gx1v2jrcew0de0hfvc
  text: |-
    ### implement — changed
    - cause: real hole in ^545x52a's guarantee. `performStop` cancels the index loop, cancels/awaits the pass task, then awaits the loop. While it awaits the loop, the loop could still call `requestIndexPassAndWait()` → `requestIndexPass()`, which created a NEW `indexPassTask` with no stop guard (its own waiter failed at once with CancellationError, so the loop ended and stop went on without that task). In the flaky test: ManualClock.advance(1 s) also wakes the index loop (300 ms idle sleep); stop cancels it during `hasIndexPassWork()`'s store read, which fails, and `hasIndexPassWork` returns `true` on error → pass requested. That pass parsed (ts 0→1) before stop returned and ran `markUncoveredLspFilesDone` (lsp 0→1) after. No LSP worker involved (no Cargo.toml → no LSP index tasks). `rebuildIndex(layer:)` during any later wait of stop had the same hole.
    - evidence (RED, deterministic seam `setIndexPassRequestHookForTesting` holding the first-pass request until the loop is cancelled, then `waitForIndexPassTaskForTesting()` after stop): `anIndexPassThatTheLoopRequestsDuringAStopWritesNoStoreAfterTheStopReturned` failed — before stop `IndexProgress(filesWalked: 1, filesParsed: 0, filesLspIndexed: 0)`, after stop `filesParsed: 1, filesLspIndexed: 1`, with an "enter index.pass" log after the stop. GREEN after fix (0.013 s).
    - fix: `isStarted: Bool` replaced by `LifecyclePhase { idle, started, stopping }` (`isStarted` now computed); `performStop` sets `.stopping` (defer `.idle`); `requestIndexPass()` starts no pass task while `.stopping`, so its caller gets CancellationError via `addIndexPassWaiter`. `cancelIndexPasses()` no longer loops (no new task can appear). Docs of stop(), requestIndexPass(), cancelIndexPasses(), rebuildIndex() updated.
    - full run: `/tmp/sah-build swift test` — 1396 tests in 123 suites passed, 0 failures; only the allowed mlx-swift_Cmlx "missing creator" warning. `swift format lint -s -r Sources Tests` clean. (A doc-only edit to rebuildIndex followed; `swift build` clean.)
    - files: Sources/FoundationModelsCodeContext/CodeContext.swift, Tests/FoundationModelsCodeContextTests/CodeContextLateEventTests.swift
    - not covered by its own test: the rebuildIndex-during-stop path (same guard line).
    - next: /review
  timestamp: 2026-12-10T12:56:15.133099+00:00
- actor: claude-code
  id: 01m9g0kkqqx7c0qczkz917key7
  text: |-
    ### test — green
    - evidence: `/tmp/sah-build swift test` exit 0 — 1396 tests in 123 suites passed, 0 failed, 0 skipped (new anIndexPassThatTheLoopRequestsDuringAStopWritesNoStoreAfterTheStopReturned passed); `swift test --package-path IntegrationTests` (venv PATH) exit 0 — 25 tests in 18 suites passed, 0 failed, 0 skipped; `swift build` exit 0; `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift` exit 0. Only warning in each run is the CLAUDE.md-allowed mlx-swift_Cmlx.bundle "missing creator for mutated node". No SWIFT_BACKTRACE. Pins in both Package.resolved: FoundationModelsExtras 2ba803a, FolderWatch 7239247, mlx-swift 6ba624b. No files changed by the test step.
    - next: review
  timestamp: 2026-12-10T12:59:45.271416+00:00
- actor: claude-code
  id: 01m9g0p1hp26sz3y643k8rc6sq
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (9788fd7) — findings 0, confirmed 0, refuted 0, attempted 7, failed 0; 2 source files reviewed, 2 .kanban files excluded by .reviewignore; no prior Review Findings sections
    - next: orchestrator merge/notify
  timestamp: 2026-12-10T13:01:04.950209+00:00
- actor: claude-code
  id: 01m9g0php7ewfz4a55jghkdwp0
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — lifecycle phase idle/started/stopping; requestIndexPass starts nothing while stopping (cause: a pass requested by the index loop while stop waited for the loop was never awaited)
    - test: green — swift test 1396/123; IntegrationTests 25/18, 0 skipped; build; lint (no SWIFT_BACKTRACE)
    - commit: 9788fd7 (branch lsp-after-stop)
    - review: clean — 0 findings
    - orchestrator check of performStop (CodeContext.swift:594-617): phase set to stopping before cancelling the loop and passes; the only pass task creation (:1260) is gated on `lifecyclePhase != .stopping`; LSP index tasks are created only in start (:438) and lifecycle calls are serialized (runAfterPriorLifecycleCalls); the watcher flush that stop waits for afterwards can only nudge requestIndexPass, which is refused while stopping.
    - merge: to main now.
  timestamp: 2026-12-10T13:01:21.479022+00:00
position_column: done
position_ordinal: ffb780
title: 'Flaky: aWatcherFlushThatAStopOvertakesWritesNoStoreAfterTheStopReturned — filesLspIndexed goes 0 to 1 after CodeContext.stop() returned'
---
Found during ^e8843n2 (branch `step5-old-tools`, HEAD d3afb24 plus the ^e8843n2 working tree, which touches no index/watcher/LSP code).

Full run `/tmp/sah-build swift test`: 1417 tests, 1 failed — `CodeContextLateEventTests.aWatcherFlushThatAStopOvertakesWritesNoStoreAfterTheStopReturned` (CodeContextLateEventTests.swift, the `#expect(result.statusAfterTheRelease == result.statusAtTheStop)`):

- statusAtTheStop: `IndexProgress(filesWalked: 1, filesParsed: 1, filesEmbedded: 0, filesLspIndexed: 0, ...)`
- statusAfterTheRelease: same, but `filesLspIndexed: 1`

The suite alone (`swift test --filter CodeContextLateEventTests`) passes (4/4, 0.44 s). Under full-suite load the test took 21 s. So an LSP index batch wrote the store (filesLspIndexed) after `context.stop()` returned — either a real late write of the LSP worker after the stop (a hole in ^545x52a's "no work after stop" guarantee), or the first LSP batch of `waitForFirstIndexPass()` was still in flight and the test reads a status the LSP worker had not yet finished before the stop. Decide which, with a test that holds the LSP batch, and fix the cause (not a longer sleep).

- [x] Reproduce deterministically (hold the LSP batch across the stop). — The writer is an index pass (markUncoveredLspFilesDone), not an LSP worker: the test workspace has no Cargo.toml, so no LSP index task exists. Reproduced by holding the index loop's pass request until stop cancels the loop.
- [x] If the LSP worker writes after `stop()` returns: make `CodeContext.stop()` wait for / cancel it, as `Watcher.stopAndWaitForFlush()` does for the watcher. — Real hole (index pass task created during stop); fixed by refusing to start a pass task while stopping.
- [x] Otherwise make the test wait for the LSP pass before the stop, so it measures only the watcher flush. — Not applicable: the cause was production code, not the test. #flaky #index