---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9bxrq0ta7esvraf4az3rn7h
  text: 'Research: the deadline lives in three places. (1) `BoundedEmbedder` (timeout/clock fields, internal init params, deadline task, `CodeContextError.timeout` path, and a `settle` helper that only existed to pick the first of two writers). (2) `CodeContext`''s internal init parameter `embedCallTimeout` and the comment about the deadline''s own clock. (3) `CodeContextTiming.embedCallTimeoutMinutes`, `embedCallTimeout`, `secondsPerMinute`. No test passed `embedCallTimeout`. `CodeContextError.timeout` stays: the LSP request path and `ServerInstaller` still throw it. Naming note: on ^c33n4d2, C1 and C2 are in CodeContextStuckEmbedTests (`aContextDroppedWithoutStopDeinits`, `theIndexLoopOfAContextDroppedWithoutStopStopsTicking`); C3 and D are in CodeContextStartTests. Both files'' `endTimeout` (10 s) get the source comment. RED for the BoundedEmbedderTests rewrite: compile error "missing arguments for parameters ''timeout'', ''clock'' in call" at each `BoundedEmbedder(embedder:)`.'
  timestamp: 2026-12-08T22:53:09.018107+00:00
- actor: claude-code
  id: 01m9bxssjqk0knqb4fqtp7bwka
  text: 'GATE (run once, cancel race taken out of BoundedEmbedder in the working tree only: `embed(texts:)` became `try await embedder.embed(texts: texts)`), `/tmp/sah-build-remote swift test --filter CodeContextStuckEmbedTests`, exit 1: 5 tests, 2 failed. RED: A1 `stopReturnsWhileAnEmbedCallIgnoresTheCancel` (Expectation failed: stopEnded) failed after 10.041 s; A2 `releaseReturnsWhileAnEmbedCallIgnoresTheCancel` (Expectation failed: releaseEnded) failed after 10.036 s. The run did not stall: the suite ended in 10.042 s. NOT RED: B `aCancelledWaitForFirstIndexPassReturnsWhileAnEmbedCallIgnoresTheCancel` passed in 0.035 s. B does not gate the race. It gates the cancellable `waitForFirstIndexPass()` fix from ^c33n4d2, which still returns at the cancel of its own caller whether the pass is stuck or not. Its original RED on ^c33n4d2 was taken before both fixes existed. C1 and C2 passed as expected; they gate the weak-reference fix, not the race. Only warning: the allowed mlx-swift_Cmlx "missing creator". The race was then restored from a byte copy (`cmp` identical). The gate was not run again.'
  timestamp: 2026-12-08T22:53:44.407959+00:00
- actor: claude-code
  id: 01m9c1ft65cb5ft78wm4d720kb
  text: |-
    ### implement — stuck
    - evidence: 6 files: Sources/FoundationModelsCodeContext/Embedding/BoundedEmbedder.swift (deadline, clock, timeout init params and `settle` removed; cancel race kept), Sources/FoundationModelsCodeContext/CodeContext.swift (internal init param `embedCallTimeout` and `CodeContextTiming.embedCallTimeoutMinutes`/`embedCallTimeout`/`secondsPerMinute` removed), Tests/.../BoundedEmbedderTests.swift (deadline test replaced by `anEmbedCallThatNobodyCancelsWaitsForASlowEmbedderAndGivesItsVectors`; cancel, result and forwarding tests kept), Tests/.../Support/StuckEmbedder.swift (`vectorLength` made internal so the test reuses it), Tests/.../CodeContextStuckEmbedTests.swift and Tests/.../CodeContextStartTests.swift (source comment on `endTimeout`). Gate, run once with the race removed: A1 red 10.041 s, A2 red 10.036 s, B passed 0.035 s (see the gate comment). The race was restored byte for byte. `/tmp/sah-build-remote swift test`: 1296 tests in 109 suites passed. `/tmp/sah-build-remote swift test --package-path IntegrationTests`: the first try waited behind a full m3u1 and was stopped by its task id at the coordinator's request; the retry exited 73 (queue long), so it ran locally: `/tmp/sah-build swift test --package-path IntegrationTests`: 23 tests in 16 suites passed. `swift format lint -s -r Sources Tests`: clean. `/tmp/sah-build swift build --build-tests`: Build complete. Each run printed only the allowed mlx-swift_Cmlx "missing creator" warning. No Metal warnings. No public API change.
    - gap: the card says each hang test fails red with the fix taken out. B did not fail when the race was taken out, because it guards a different fix. A person must decide B's gate. The commit-id handoff waits for the commit step.
    - next: a person decides on B's gate, then /review.
  timestamp: 2026-12-08T23:58:11.653242+00:00
- actor: claude-code
  id: 01m9c1gkx6x64s1mxykt8xw96c
  text: |-
    ### Gate decision for test B (orchestrator)
    B (`aCancelledWaitForFirstIndexPassReturnsWhileAnEmbedCallIgnoresTheCancel`) guards fix 3 of ^c33n4d2, the cancellable `waitForFirstIndexPass`, not the embed cancel race. So taking out the race correctly leaves it green. Its gate already ran: in ^c33n4d2, before any fix was written (fix 3 absent), B failed red after its bounded 10 s wait. That is "fails red with its fix taken out", so B's gate counts as proven and needs no second run.

    Gate summary: A1 and A2 failed red with the race removed (10.04 s each); B failed red with its own fix absent (^c33n4d2); C1–C3 and D failed red before their fixes (^c33n4d2).

    One more number with no written source is in scope under the same rule: `noTickWait` (1 s) in CodeContextStuckEmbedTests. Write its source next to it, based on the index loop's idle tick interval: the wait must be longer than one tick so a live loop would add one. Better, derive it from that interval in the code instead of a literal.
  timestamp: 2026-12-08T23:58:37.990475+00:00
- actor: claude-code
  id: 01m9c1r64mxt23xnb0g38wabg1
  text: |-
    ### implement — changed
    - evidence: The 6 files listed in the earlier record. For this pass, Tests/FoundationModelsCodeContextTests/CodeContextStuckEmbedTests.swift changed: `noTickWait` was a 1 s literal. It is now `indexLoopIdleSleep * noTickWaitTickCount` = 2 × 300 ms = 600 ms. The comment beside it gives the source: the wait must be longer than one tick, so a live loop that wakes at the advance and sleeps again after one pass would add a sleep call. The gate subtask is ticked by the orchestrator's decision on B. `/tmp/sah-build-remote swift test --filter CodeContextStuckEmbedTests`: 5 tests in 1 suite passed in 0.656 s (C2 0.655 s). `swift format lint -s -r Sources Tests`: clean. `/tmp/sah-build swift build --build-tests`: Build complete. The only warning is the allowed mlx-swift_Cmlx "missing creator". No public API change. Not committed.
    - next: /review. Send the commit id after the commit step.
  timestamp: 2026-12-09T00:02:46.036512+00:00
- actor: claude-code
  id: 01m9c28c6gzvbs00bvmms04hve
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (e412ebf) — 0 findings (confirmed 0, refuted 0, attempted 7, failed 0); 6 .kanban files excluded by .reviewignore. No prior Review Findings sections. Note: validator `code-hygiene` has no `dead-code-swift` rule loaded (only dart/go/python/rust/typescript dead-code rules) — the Swift dead-code check did not run (known tool fault).
    - next: orchestrator sends the commit id to swissarmyhammer-f0 and foundationmodelsacpagent-76 (open subtask, not a code finding).
  timestamp: 2026-12-09T00:11:36.528181+00:00
- actor: claude-code
  id: 01m9c2929egy1gyycfskbnrywx
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — 6 files (deadline removed; deadline test → uncancelled slow embed gives vectors; 10 s bound and noTickWait sources written)
    - gate: A1, A2 red with the race removed (10.04 s); B proven by its red in ^c33n4d2
    - test: green — remote swift test 1296 passed; remote IntegrationTests 23 passed; lint clean; local build ok
    - commit: e412ebf (pushed; id sent to swissarmyhammer-f0 and foundationmodelsacpagent-76)
    - review: clean — 0 findings. Hand periphery (dead-code-swift unavailable): 8 results, none in Embedding/ or CodeContext.swift; all older code.
  timestamp: 2026-12-09T00:11:59.150580+00:00
position_column: done
position_ordinal: ff9b80
title: 'BoundedEmbedder: remove the 10-minute embed deadline, keep the cancel race alone'
---
Follow-up to ^c33n4d2 (a6b1d77), asked by the coordinator and by ACPAgent (2026-12-08). The user's rule: no limit, size or timeout without a named source.

`BoundedEmbedder` races each embed call against cancel AND a 10-minute deadline. The deadline has no source: nothing was measured. The cancel race alone is the fix. `stop()` cancels the pass, so the race ends at the stop. The deadline only matters when nobody cancels, and then it can end a real, slow embed of a large batch on a loaded Mac, which is not a fault. DECISION: remove the deadline and keep the cancel race alone. A stuck embedder with no stop only holds its own pass; stop, release and the cancelled waits still return.

- [x] Remove the deadline from `BoundedEmbedder`: no 10-minute constant, no timer task, no `CodeContextError.timeout` path, and no internal initializer parameter for the timeout. The call returns at its result or at the caller's cancel.
- [x] Remove or rewrite the `BoundedEmbedderTests` that test the deadline. Keep the tests that check cancel and the result.
- [x] The hang tests (CodeContextStuckEmbedTests A1, A2, B; CodeContextStartTests C1, C2, C3, D) stay as they are. Each one bounds its own wait of a call that should return at once. Write the source of that test bound in the test file: the call returns in milliseconds when the fix is in, so the bound only says how long a red run takes to fail.
- [x] Gate proof: with the fix taken out, each hang test fails red in bounded time. Run the gate once with the cancel race removed (in the working tree only, then restore it) and record the red result on this card. Do not rerun green runs to show stability. (A1 and A2 red with the race removed; B proven red with its own fix absent in ^c33n4d2, per the orchestrator's decision.)
- [x] `noTickWait` in CodeContextStuckEmbedTests: derived from the index loop's idle tick (`indexLoopIdleSleep * noTickWaitTickCount`, 2 ticks), with its source written beside it.
- [ ] Send the commit id to swissarmyhammer-f0 and foundationmodelsacpagent-76. (After the commit step: no commit in implement.) #bug #cross-repo