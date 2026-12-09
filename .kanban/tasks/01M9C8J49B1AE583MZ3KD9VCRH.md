---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9cs7c1hhxnqd6rxx2tx1gnp
  text: |-
    ### Also take at this card: the Extras pin 48e91db (repo pin 7b5649c)
    It fixes two texts of a `.graph` group. The guidance now reads "Code is reached through GraphQL, in the group code.", and `countedFiltersLine` names `search` for a group that has search and no `list`. Run `swift package update FoundationModelsExtras` at the root and in IntegrationTests, directly. Then re-record any golden or test that holds the old text, in the same commit, and say which ones changed.
  timestamp: 2026-12-09T06:53:00.849639+00:00
- actor: claude-code
  id: 01m9ct2c1zp2bjszs60567frzs
  text: |-
    Research (implement):
    - Extras: `swift package update FoundationModelsExtras` at the root and in IntegrationTests resolved main at 7b5649c (contains 48e91db). Package.resolved is gitignored in both, so the pin leaves no tracked diff. grep of Sources/Tests/IntegrationTests/Tests finds no golden or test holding the old texts ("… are managed through GraphQL, in the group code." or "The total of list is a number for"); the group states its own `groupDescriptions`, which already say "The total of search is a number for each request." So no golden needs a re-record (to be confirmed by the unit run).
    - The ready signal needs no source change: `FSEventsFileEventSource(watcher:)` is public, and `FolderWatcher.stateChanges()` / `states` are public. A test that gives its own `FolderWatcher` can wait until `states[FolderWatcher.folderURL(ofEventPath: FolderWatcher.eventPath(of: root))] == .live`. The keys are in event-path form (/tmp -> /private/tmp). The IntegrationTests manifest must name the FolderWatch product (same URL and branch as ../Package.swift) to import it.
    - At the proof FolderWatch gives a batch with compareReason `.live`, which the source turns into `.eventsLost`, and the Watcher runs a whole-tree reconcile. A later loss flagged by FSEvents (MustScanSubDirs etc.) is `.eventsLost` too. So "file is dirty in the store" covers both the raw event and the reconcile; the rewrite loop is the only part that hides a silent loss.
  timestamp: 2026-12-09T07:07:45.599931+00:00
- actor: claude-code
  id: 01m9ctrr8pr92efahm9mykwxmg
  text: |-
    Measurements (2026-12-09, scratch test, since deleted). Each trial had its own FolderWatcher and Watcher (debounce 200 ms) on a fresh /tmp workspace, with a recording FileEventSource around FSEventsFileEventSource. It ran 10 trials one at a time, then 5 rounds of 4 trials at once.
    - Round 1, time from `Watcher.start()` until `FolderWatcher.states[root] == .live`: local (Mac, 30 processors, load 40–43) max 0.34 s; remote m3u1 (32 processors, load 25→19) max 18.8 s.
    - Round 2 waited for the proof batch (eventsLost) and its reconcile to end, then wrote a.rs once. Remote m3u1 (load 18.6→10.6): live max 15.2 s. The write's own raw `.changed` event came 0.17–50.5 s after the write, and a.rs was dirty in the store at most 50.7 s after it. The 4 parallel trials of a round got their events at the same moment, which shows a machine-wide stall of fseventsd, not one lost stream. Local (load 61–71): the event came within 0.035 s, and the file was dirty within 0.354 s.
    - Loss: of 30 remote and 30 local trials in round 2, no write was lost, and no `eventsLost` came after a write. Every write got its own raw event. The slow 2026-12-08 failures fit a delivery latency of more than 30 s, not a lost event.
    - Bounds chosen: live wait = 2 × 18.8 s, rounded up to 40 s. Event wait = 2 × 50.5 s, rounded up to the next 10 s, 110 s. Test time limit = 3 minutes, the whole minutes that cover 40 + 110 s plus setup.
  timestamp: 2026-12-09T07:19:58.998392+00:00
- actor: claude-code
  id: 01m9cv0m3sbv4vn6sy3yfewwrf
  text: |-
    ### implement — changed
    - evidence: 2 files changed: IntegrationTests/Package.swift (adds the FolderWatch product, with the same URL and branch as ../Package.swift) and IntegrationTests/Tests/FoundationModelsCodeContextIntegrationTests/RealFSEventsWatcherTests.swift. No source change and no public API change.
    - The test: each test gives its own `FolderWatcher` to `FSEventsFileEventSource(watcher:)`. It polls `states[eventPath(root)] == .live` within liveBudget (40 s, which is 2 × the measured 18.8 s maximum), and only then writes or moves, ONE time. It then waits for the store's dirty set within deliveryBudget (110 s, which is 2 × the measured 50.5 s maximum on m3u1, rounded up to the next 10 s). The time limit is 3 minutes. The `registrationDelay` and the rewrite loop are gone. The assertion reads the store, so either a raw event or the eventsLost reconcile satisfies it. No loss after live was seen in 60 trials. Measurements and margins are in the type doc.
    - Extras pin: main at 7b5649c (contains 48e91db), root and IntegrationTests. Package.resolved is gitignored. No golden or test held the old `.graph` texts, so no re-record was needed (the unit run is green).
    - Runs (each one time): remote m3u1 `swift test --package-path IntegrationTests`: 23 tests in 16 suites passed, exit 0. RealFSEventsWatcherTests passed after 15.3 s. Local IntegrationTests: 23/16 passed, exit 0, RealFSEventsWatcherTests in 0.639 s. Root `swift test`: 1353 tests in 117 suites passed. `swift build --build-tests`: complete. `swift format lint -s -r` on Sources, Tests, IntegrationTests/Tests and IntegrationTests/Package.swift: clean. The only warning was the allowed mlx-swift_Cmlx "missing creator" one; no Metal warnings.
    - next: /review
  timestamp: 2026-12-09T07:24:16.889773+00:00
- actor: claude-code
  id: 01m9cvgsqg2chayztb91t3qdwn
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (e6b62e1) — 0 findings, 0 confirmed, 0 refuted; 7 validator runs attempted, 0 failed; 2 source files reviewed (2 .kanban files excluded by .reviewignore). No prior Review Findings sections. Note: validator rule code-hygiene/dead-code-swift is not available (code-hygiene ships dead-code, dead-code-dart/go/python/rust/typescript only).
    - next: task moved to done
  timestamp: 2026-12-09T07:33:06.928440+00:00
- actor: claude-code
  id: 01m9cvh2agch1vax672m31tcqw
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — RealFSEventsWatcherTests waits for its own FolderWatcher to be live; liveBudget 40 s, deliveryBudget 110 s (2× the 2026-12-09 measurement on m3u1); IntegrationTests names FolderWatch; Extras 7b5649c
    - test: green — sah-build-first swift test 1353 passed; IntegrationTests 23 passed locally AND on the loaded remote; lint clean; build ok
    - commit: e6b62e1
    - review: clean — 0 findings
  timestamp: 2026-12-09T07:33:15.728376+00:00
position_column: done
position_ordinal: ffa280
title: 'RealFSEventsWatcherTests: wait for the watch to be live, not a 500 ms guess; give the event wait a sourced bound'
---
Found during ^72y971r (2026-12-08). Two tests in `IntegrationTests/Tests/FoundationModelsCodeContextIntegrationTests/RealFSEventsWatcherTests.swift` failed on a loaded remote Mac (m3u1, load 74 on 32 cores). That Mac's fseventsd took 14–16 s to send a new stream's first event, and more than 30 s in the failing run. They pass in 0.945 s on this Mac. The old FolderWatch pin (6473c56) was just as slow there, so the cause is not FolderWatch and not the repo code. A deterministic burst test (fake FSEvents and a fake clock) showed no missed first event.

Two defects in the tests, under the user's rule that no limit or timeout goes in without a named source:
1. `registrationDelay` (500 ms) has no source and waits for nothing: `Watcher.start()` returns before `FolderWatcher.watch` runs (Sources/FoundationModelsCodeContext/Index/Watcher.swift, `FSEventsFileEventSource.start` only starts a background task).
2. `deliveryBudget` (30 s) cites only a prose measurement of a bare FSEvents stream from 2026-09-29 (25580e4). That measurement also saw 2 of 6 writes get no event in 60 s. So the budget cannot tell a lost event from a slow one.

- [x] Replace the 500 ms delay with a real signal: wait until the test's own `FolderWatcher` reports the root as live (proved), or expose a ready signal from `FSEventsFileEventSource` for tests.
- [x] Give the event wait a bound with a named source, measured after the stream is live. Record the measurement and its margin in the test file.
- [x] If an event can be lost after the stream is proved live (the 2026-09-29 note), assert on the compare/reconcile that FolderWatch then runs (eventsLost), not on one raw event.
- [x] Run the suite once on the loaded remote and once locally, with no rerun to green. #test-hygiene #test-flake