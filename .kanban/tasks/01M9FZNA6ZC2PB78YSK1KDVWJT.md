---
assignees:
- claude-code
position_column: todo
position_ordinal: 8c80
title: 'Flaky: aWatcherFlushThatAStopOvertakesWritesNoStoreAfterTheStopReturned — filesLspIndexed goes 0 to 1 after CodeContext.stop() returned'
---
Found during ^e8843n2 (branch `step5-old-tools`, HEAD d3afb24 plus the ^e8843n2 working tree, which touches no index/watcher/LSP code).

Full run `/tmp/sah-build swift test`: 1417 tests, 1 failed — `CodeContextLateEventTests.aWatcherFlushThatAStopOvertakesWritesNoStoreAfterTheStopReturned` (CodeContextLateEventTests.swift, the `#expect(result.statusAfterTheRelease == result.statusAtTheStop)`):

- statusAtTheStop: `IndexProgress(filesWalked: 1, filesParsed: 1, filesEmbedded: 0, filesLspIndexed: 0, ...)`
- statusAfterTheRelease: same, but `filesLspIndexed: 1`

The suite alone (`swift test --filter CodeContextLateEventTests`) passes (4/4, 0.44 s). Under full-suite load the test took 21 s. So an LSP index batch wrote the store (filesLspIndexed) after `context.stop()` returned — either a real late write of the LSP worker after the stop (a hole in ^545x52a's "no work after stop" guarantee), or the first LSP batch of `waitForFirstIndexPass()` was still in flight and the test reads a status the LSP worker had not yet finished before the stop. Decide which, with a test that holds the LSP batch, and fix the cause (not a longer sleep).

- [ ] Reproduce deterministically (hold the LSP batch across the stop).
- [ ] If the LSP worker writes after `stop()` returns: make `CodeContext.stop()` wait for / cancel it, as `Watcher.stopAndWaitForFlush()` does for the watcher.
- [ ] Otherwise make the test wait for the LSP pass before the stop, so it measures only the watcher flush. #flaky #index