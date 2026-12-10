---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9ebhrp21aw172bcb3kxmcn3
  text: |-
    ### condition from Extras / the coordinator (2026-12-09)
    - Extras branch is now `changelog-capacity` 96eb07d.
    - The capacity needs a NAMED SOURCE: a fact of the feed (e.g. the most files one index pass changes, or a measured value with its measurement). "1024, enough" is refused.
    - Alternative with no number: if each change names its items by id (ours: ChangedIDs = changed/removed file paths), use Extras' `KeyedChangeLog` with the id as key. Prefer this if it fits.
    - A reader behind the capacity gets RESYNC_REQUIRED (a named gap).
    - ^yph8qd9 and ^ctjzsdm merge in ONE window, opened when both branches are ready, after the security work.
  timestamp: 2026-12-09T21:32:30.274168+00:00
- actor: claude-code
  id: 01m9emv47hc39y15nr2e6d0293
  text: |-
    ### research — KeyedChangeLog against the index feed (Extras d694dea, and changelog-capacity 96eb07d)

    **The data fits.** Each change of `Store.indexChanges` names its items by id: `ChangedIDs.changed` / `.removed` are workspace-relative file paths. Mapping: `append(ids, key: paths[0], relatedKeys: paths.dropFirst())`, audience `.trusted` (the agent's endpoint), resolver `IDChange(cursor: entry.cursor, at: entry.at, ids: entry.event)` (that init exists). "Read again" semantics hold: `changed` = read the file again, `removed` = gone, and a delete is the newest change of its key so a far-behind reader still gets it. A far-behind reader gets the newest change of each path, in append order, with no RESYNC_REQUIRED for a lost older change; RESYNC_REQUIRED stays for a cursor that does not open, is of another log (epoch), is after the newest change, or is before a `dropHistory(of:)`. Memory: one kept change per path ever seen (deletes included) for the life of the Store.

    **The API does not fit: KeyedChangeLog has no `finishAll()`.** Not on d694dea, not on `changelog-capacity` 96eb07d (`git grep "func finishAll"` finds only `ChangeLog`). The owner of a KeyedChangeLog has no way to end its live streams; a stream ends only when the reading task is cancelled. `CodeContext.stop()` documents and calls `await indexChanges.finishAll()` ("ends the stream of each `changes(after:)` subscription of `indexChanges`, with no error. The change log stays open"), and `CodeContextStartTests.stopEndsEachChangesSubscription` holds it ("a subscriber of a stopped context does not wait for all time"). The reader task belongs to the GraphQL transport, not to CodeContext, so we cannot cancel it. Dropping the log instance does not end it either: a read waiting in `next(for:holding:)` keeps the actor alive and its continuation is stored in the actor. A wrapper registry of our own around the keyed streams would duplicate the subscriber bookkeeping Extras owns — not done.

    Other differences (not blockers, noted for the move): RESYNC_REQUIRED reason becomes one fixed text ("The endpoint cannot resume after this cursor.") — no test of ours asserts the reason text; `cursor` becomes `cursor(for: .trusted)` (throws, only for the restricted seal); `changes(after:)` becomes `changes(after:for: .trusted)`; an older multi-path change stays while it is the newest change of any one of its paths, so a reader can see a path in two entries when it changed alone after a batch; the subscription field description gains one additive sentence ("A reader that is behind gets the newest change of each file.") — the golden diff would be additive.

    **Capacity alternative (ChangeLog):** no named source exists in this feed. An entry is one index pass, one LSP batch, or one delete event (`deleteFile`, `deleteFiles(atOrBelow:)`, `deleteFiles(filePaths:)`); how many of them come while a reader is away is the edit rate times the absence, which no fact of the feed bounds. The only fact-of-feed count (the number of indexed files = distinct keys) bounds a keyed log, not a count of entries. Per the card: no source, so asking.
  timestamp: 2026-12-10T00:14:54.193460+00:00
- actor: claude-code
  id: 01m9emv8qg4yvyf03t7p8eqh0a
  text: |-
    ### implement — stuck
    - evidence: no files changed. `KeyedChangeLog` (Extras d694dea and `changelog-capacity` 96eb07d) has no `finishAll()`; `CodeContext.stop()` documents and calls `indexChanges.finishAll()`, held by `CodeContextStartTests.stopEndsEachChangesSubscription`. ChangeLog capacity: no named source exists in this feed (entries per reader absence = edit rate x absence).
    - proposal: Extras adds `KeyedChangeLog.finishAll()` with the contract of `ChangeLog.finishAll()` (each live stream finishes with no error; the log stays open; kept changes and cursors do not change), ideally on `changelog-capacity` so both land in the one merge window. Then this card moves `Store.indexChanges` to `KeyedChangeLog<ChangedIDs, String>` with the mapping recorded in the research comment — no number anywhere.
    - next: a human / Extras decides: add `finishAll()` to KeyedChangeLog (preferred), or name a capacity source.
  timestamp: 2026-12-10T00:14:58.800386+00:00
- actor: claude-code
  id: 01m9emvxyz4aczttrjg8j3a6t1
  text: |-
    ### blocked on Extras — asked (2026-12-09)
    - Asked foundationmodelsextras-4c to add `KeyedChangeLog.finishAll()` (ChangeLog's meaning), ideally on `changelog-capacity` for the same window. With it, this card moves Store.indexChanges to KeyedChangeLog<ChangedIDs, String> per the research comment; no capacity number.
    - No named source for a ChangeLog capacity exists in this feed, so there is no number fallback. Branch `keyed-changelog` (from 001a696) has no commits yet.
  timestamp: 2026-12-10T00:15:20.543458+00:00
- actor: claude-code
  id: 01m9en9bn4z7fzw6dda3hw02dv
  text: |-
    ### unblocked — Extras main 83cd10a has `KeyedChangeLog.finishAll()` (2026-12-09)
    - Additive, not window-bound. Meaning as ChangeLog: each live stream ends with no error (a waiting read too); the log stays open; kept changes and cursors unchanged; a change that waited unread is given again to a new subscription after its cursor. Extras test: KeyedChangeLogTests.finishAllEndsEachStream.
    - Next: `swift package update FoundationModelsExtras` to 83cd10a (or newer main), then move Store.indexChanges to KeyedChangeLog<ChangedIDs, String> per the research comment; no capacity number. Runs after ^mpq3f7f.
  timestamp: 2026-12-10T00:22:40.548032+00:00
- actor: claude-code
  id: 01m9enwbpjpdjwmm7wsgb4ej9w
  text: |-
    ### picked up — Extras moved to 83cd10a
    - `swift package update FoundationModelsExtras` (root and IntegrationTests): d694dea -> 83cd10a in both Package.resolved (gitignored, so no diff in git). No other pin moved: FolderWatch 7239247, mlx-swift 6ba624b unchanged (diffed both files).
    - Extras log d694dea..83cd10a: 4501e4c (PersonNotice, additive: new defaulted `personNoticeSink`/`notices` params), 9cbb447 (internal RunList refactor), 83cd10a (KeyedChangeLog.finishAll). Nothing breaks our sources by reading; the build confirms.
    - Uses of the index log: Store.indexChanges, CodeContext.indexChanges (+ stop's finishAll), CodeContextGraph.init(operating:rootDirectory:changeLog:), CodeContextGraphResolver.changeLog/cursor/changes, the `changes` SubscriptionField (ChangeLogEntry -> IDChange), tests IndexChangeLogTests, CodeContextStartTests.stopEndsEachChangesSubscription, CodeContextGraphGateTests (`changeLog: ChangeLog()`).
    - KeyedChangeLog.cursor(for:) throws, so Query.cursor's resolver becomes `async throws`.
  timestamp: 2026-12-10T00:33:03.186229+00:00
- actor: claude-code
  id: 01m9ep50qq82hw3myacxr3db0p
  text: |-
    ### implement — changed
    - What landed: `Store.indexChanges` is now `IndexChangeLog` = `KeyedChangeLog<ChangedIDs, String>` (new `Index/IndexChangeLog.swift`). An extension `append(_ ids: ChangedIDs)` makes the first path the key and the rest `relatedKeys`, in the order added, changed, removed. The audience is `.trusted` everywhere: `Query.cursor` (its resolver is now `async throws`), `searchSymbols`' catalog cursor, and `Subscription.changes` (`changes(after:for: .trusted)`, entry -> `IDChange(cursor:at:ids:)`). `CodeContext.stop()` still calls `indexChanges.finishAll()`, which is now the keyed log's. No capacity number is used anywhere.
    - Golden: one change only, the sentence "A reader that is behind gets the newest change of each file." added to the `changes` description (the sentence the research comment named). ARCHITECTURE.md "The change log of the index" now describes the keyed log.
    - Tests (IndexChangeLogTests): aResumeAfterACursorGivesOnlyTheLaterChanges, aCursorOfAnotherLogGivesResyncRequired, aFileChangedManyTimesIsOneEntry, aReaderFarBehindGetsTheNewestChangeOfEachPath, aReaderFarBehindGetsTheDeleteOfAFile. RED on the old ChangeLog: the 3 behavior tests failed, 2 with RESYNC_REQUIRED "left the buffer of the newest 1024 changes" and 1 with 3 entries where 1 was expected. GREEN after the move. The far-behind count (2048) is a test constant, documented as twice Extras' default `ChangeLog.init(capacity:)` of 1024. `stopEndsEachChangesSubscription` passes.
    - evidence: `/tmp/sah-build swift test`: 1385 tests in 119 suites passed, and the only warning is the allowed mlx-swift_Cmlx "missing creator". IntegrationTests was not run: none of its sources use the change log, and only its Extras pin moved.
    - Card description boxes are not checked. Box 1 (state a capacity) is replaced by the keyed log, which the coordinator chose. Box 2 (merge window) is for the commit/merge steps.
    - next: /review, then commit, then merge in the window with ^ctjzsdm.
  timestamp: 2026-12-10T00:37:46.871878+00:00
- actor: claude-code
  id: 01m9epj036psn0vjdk8n0fnq16
  text: |-
    ### test — green
    - evidence: `/tmp/sah-build swift test`: 1385 tests in 119 suites passed, 0 failed, 0 skipped. `swift test --package-path IntegrationTests` (venv on PATH): 25 tests in 18 suites passed, 0 skipped. `swift build`: Build complete. `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift`: clean. Only warning: the allowed mlx-swift_Cmlx "missing creator".
    - first run was red: CodeContextE2ETests.isReadyIsFalseWhileAnAutoInstallIsPendingAndTrueOnceItResolves failed under load (24 s run) with `Expectation failed: isReady` and `finalState == .notFound`; it passed alone in 0.06 s (the load-sensitive test of ^7bc372z).
    - fix (deterministic, no larger timeout): that test and CodeContextManagerTests.injectedInstallRunnerReachesEachPerRootContextSupervisor now wait for isReady with `waitUntil` with no timer, and carry `.timeLimit(.minutes(testTimeLimitMinutes))` to stop a wait that cannot end. The constants readyAfterInstallTimeout and readyAfterInstallTimeoutSeconds in TestSupport.swift were removed (no readers left).
    - next: review
  timestamp: 2026-12-10T00:44:52.198473+00:00
- actor: claude-code
  id: 01m9epjearsbbdgkc3xyas3taf
  text: |-
    ### commit — changed
    - checkpoint on branch keyed-changelog (green on Extras 83cd10a: 1385 unit, 25 integration, 0 skipped; includes the ^7bc372z wait fix)
    - next: move Extras to the window main fcac2a8, full run again, then review HEAD~1..HEAD (plus any fix commit)
  timestamp: 2026-12-10T00:45:06.776966+00:00
- actor: claude-code
  id: 01m9eq3n951n9yghq3gke3mdtd
  text: |-
    ### test — green
    - Extras moved 83cd10a -> fcac2a8 (main) in Package.resolved and IntegrationTests/Package.resolved via `swift package update FoundationModelsExtras` only. Diff of both files shows that one revision line only: FolderWatch 7239247 and mlx-swift 6ba624b did not move.
    - swift build --build-tests: complete, no errors; swift test: 1385 tests in 119 suites passed; swift test --package-path IntegrationTests (venv on PATH): 25 tests in 18 suites passed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift: clean.
    - Only warning: the allowed mlx-swift_Cmlx "missing creator for mutated node" warning.
    - No source change needed: no ChangeLog without capacity, no missing nameHints:, no group-check problem. Uncommitted: Package.resolved, IntegrationTests/Package.resolved.
    - next: review/commit the two Package.resolved bumps.
  timestamp: 2026-12-10T00:54:30.949205+00:00
- actor: claude-code
  id: 01m9eq893v6vp0sf5qe092bb9s
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (dcb1128) — 1 finding (1 confirmed, 3 refuted, 21 attempted): Tests/FoundationModelsCodeContextTests/IndexChangeLogTests.swift:288 completeness/invariant-propagation (`changes(after:in:)` lacks the `firstChange` no-change precondition; a call with no change after the cursor waits forever instead of failing). ARCHITECTURE.md and the golden had no matching validator.
    - next: implement the finding (add `try #require(newest != cursor)` to `changes(after:in:)`, document it, give its callers a `.timeLimit`), then re-run /review yph8qd9 on that commit.
  timestamp: 2026-12-10T00:57:02.331406+00:00
- actor: claude-code
  id: 01m9eq8pc4s2j2skz007ctf7ms
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — KeyedChangeLog by file path; ^7bc372z wait fix
    - test: green — Extras fcac2a8: swift test 1385/119; IntegrationTests 25/18, 0 skipped; lint clean
    - commit: dcb1128 (branch keyed-changelog)
    - review: findings — Tests/FoundationModelsCodeContextTests/IndexChangeLogTests.swift:288 (changes(after:in:) helper can wait forever when no change follows the cursor)
  timestamp: 2026-12-10T00:57:15.908615+00:00
- actor: claude-code
  id: 01m9eqc3xnk90xb332ebfd3v10
  text: |-
    ### implement — changed
    - finding IndexChangeLogTests.swift:288 (completeness/invariant-propagation) worked and checked: `changes(after:in:)` now opens with `try #require(newest != cursor)` (as `firstChange` does), and its doc says a call with no change after `cursor` fails instead of waiting; the Throws line names the `#require` failure.
    - whole file swept: every test that reads the stream through either helper (`changes` or `firstChange`) now carries `.timeLimit(.minutes(testTimeLimitMinutes))`. Six tests gained it: aResumeAfterACursorGivesOnlyTheLaterChanges, aCursorOfAnotherLogGivesResyncRequired, aFileChangedManyTimesIsOneEntry, aDeleteOfAnIndexedFileRecordsThePathAsRemoved, aTreeSitterPassRecordsTheParsedFilesAsChangedInOneChange, anLSPBatchRecordsTheIndexedFilesAsChanged. The only two tests without one (aDeleteOfAPathThatTheIndexDoesNotHoldRecordsNoChange, aTreeSitterPassWithNoDirtyFileRecordsNoChange) compare cursors only and open no stream.
    - the foreign-cursor test still passes the new precondition: a cursor of another log carries another epoch, so it is never the store's newest cursor.
    - no meta-test of the test helper was added (test-only code; the precondition is the fix the finding names).
    - evidence: `/tmp/sah-build swift test --filter IndexChangeLog`: 13 tests in 1 suite passed; `/tmp/sah-build swift test`: 1385 tests in 119 suites passed, 0 failed; `swift format lint -s -r Tests`: clean. Only warning: the allowed mlx-swift_Cmlx "missing creator". Package.resolved not touched.
    - next: test, commit, then /review yph8qd9.
  timestamp: 2026-12-10T00:59:08.085072+00:00
- actor: claude-code
  id: 01m9eqce8q7zf75scknkxjk70n
  text: |-
    ### test — green
    - evidence: Extras fcac2a8: /tmp/sah-build swift test 1385/119 passed (implement step's full run); swift format lint clean. IntegrationTests not re-run: one unit-test file changed; 25/25, 0 skipped on dcb1128 with fcac2a8.
    - next: commit, review HEAD~1..HEAD
  timestamp: 2026-12-10T00:59:18.679616+00:00
- actor: claude-code
  id: 01m9eqdvp35h7znfraj69j7s9a
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (cde2398) — 0 findings (0 confirmed, 0 refuted, 7 attempted, 0 failed); 1 file reviewed (IndexChangeLogTests.swift), .kanban/ ignored. Prior finding IndexChangeLogTests.swift:288 resolved: `try #require(newest != cursor)` added before the stream loop in `changes(after:in:)`, doc comment updated, `.timeLimit(.minutes(testTimeLimitMinutes))` on each stream-reading test.
    - next: orchestrator's subtask — full run, merge to main, send the id to Extras and the coordinator.
  timestamp: 2026-12-10T01:00:05.187034+00:00
- actor: claude-code
  id: 01m9eqe48xbmr0nqqwz4q7t7km
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — read helper requires a change after the cursor; .timeLimit on stream tests
    - test: green — Extras fcac2a8: swift test 1385/119; lint clean
    - commit: cde2398 (branch keyed-changelog)
    - review: clean — 0 findings; prior :288 resolved
    - merge: to main now.
  timestamp: 2026-12-10T01:00:13.981421+00:00
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: done
position_ordinal: ffb180
title: The index change log is a KeyedChangeLog by file path (no capacity number)
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09): `ChangeLog.init(capacity:)` loses its default (branch `changelog-capacity`); a capacity needs a named source, and none exists in this feed (see the research comment). The coordinator's alternative: Extras' `KeyedChangeLog` with the item id as key, no number. Extras main 83cd10a added `KeyedChangeLog.finishAll()` (ChangeLog's meaning), which `CodeContext.stop()` needs.

- [x] Move `Store.indexChanges` from `ChangeLog<ChangedIDs>()` to `KeyedChangeLog<ChangedIDs, String>` keyed by file path (Extras main 83cd10a); no capacity number. Keep the `changes(after:)` contract: RESYNC_REQUIRED for a bad/foreign/ahead cursor; a reader far behind gets each path's newest change; `stop()` ends each subscription (finishAll).
- [ ] Full run, review, merge to main, send the id to Extras and the coordinator. #cross-repo

## Review Findings (2026-12-09 18:54)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 13 file(s) reviewed, 6 not reviewed.

> 4 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 4 file(s)

> 2 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql` — no validator matches this file

- [x] `Tests/FoundationModelsCodeContextTests/IndexChangeLogTests.swift:288` `completeness/invariant-propagation` — The new `changes(after:in:)` helper has no guard for the no-change case, but its sibling `firstChange(after:in:)` does. `firstChange` opens with `try #require(... cursor(for: .trusted) != cursor)`, so a test with no change after the cursor fails at once. `changes` reads `newest` and then iterates the live stream. If `newest == cursor`, no entry ever has `entry.cursor == newest`, so the loop never breaks and waits on a stream that does not end. The helper's own doc comment says the read ends at the newest cursor, so it does not handle this case. Any future test that calls it without first recording a change hangs instead of failing. The three call sites that use it today all record a change first, so the hang is latent rather than failing now. Add the same precondition used by `firstChange` before the loop, for example `try #require(newest != cursor)`, and document that a call with no change after `cursor` fails instead of waiting. Consider also giving the tests that call `changes` a `.timeLimit`, as the far-behind tests already have.
