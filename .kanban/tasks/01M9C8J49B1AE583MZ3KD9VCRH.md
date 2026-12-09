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
position_column: todo
position_ordinal: 8f80
title: 'RealFSEventsWatcherTests: wait for the watch to be live, not a 500 ms guess; give the event wait a sourced bound'
---
Found during ^72y971r (2026-12-08). Two tests in `IntegrationTests/Tests/FoundationModelsCodeContextIntegrationTests/RealFSEventsWatcherTests.swift` failed on a loaded remote Mac (m3u1, load 74 on 32 cores). That Mac's fseventsd took 14–16 s to send a new stream's first event, and more than 30 s in the failing run. They pass in 0.945 s on this Mac. The old FolderWatch pin (6473c56) was just as slow there, so the cause is not FolderWatch and not the repo code. A deterministic burst test (fake FSEvents and a fake clock) showed no missed first event.

Two defects in the tests, under the user's rule that no limit or timeout goes in without a named source:
1. `registrationDelay` (500 ms) has no source and waits for nothing: `Watcher.start()` returns before `FolderWatcher.watch` runs (Sources/FoundationModelsCodeContext/Index/Watcher.swift, `FSEventsFileEventSource.start` only starts a background task).
2. `deliveryBudget` (30 s) cites only a prose measurement of a bare FSEvents stream from 2026-09-29 (25580e4). That measurement also saw 2 of 6 writes get no event in 60 s. So the budget cannot tell a lost event from a slow one.

- [ ] Replace the 500 ms delay with a real signal: wait until the test's own `FolderWatcher` reports the root as live (proved), or expose a ready signal from `FSEventsFileEventSource` for tests.
- [ ] Give the event wait a bound with a named source, measured after the stream is live. Record the measurement and its margin in the test file.
- [ ] If an event can be lost after the stream is proved live (the 2026-09-29 note), assert on the compare/reconcile that FolderWatch then runs (eventsLost), not on one raw event.
- [ ] Run the suite once on the loaded remote and once locally, with no rerun to green. #test-hygiene #test-flake