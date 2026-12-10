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
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: doing
position_ordinal: '8580'
title: 'Extras `ChangeLog.init(capacity:)` has no default: state the index change log''s capacity with its source'
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras branch `changelog-capacity` 044f7ef removes the default capacity 1024 of `ChangeLog.init(capacity:)` (no named source; the user's rule: no number without a source). It merges in a window the coordinator gives; until then the argument keeps its default on Extras main.

- [ ] Sources/FoundationModelsCodeContext/Index/Store.swift:107 `ChangeLog<ChangedIDs>()` (check the line; also `git grep -n "ChangeLog<"` for every other one in Sources, Tests, IntegrationTests): state a capacity, with its reason in a doc comment — how many changes a reader (a `changes(after:)` subscriber) can fall behind before it gets RESYNC_REQUIRED. Derive it from a measured or named source (for example: each entry is one index pass or one batch; how many passes can happen while a reader is away), not a guess; if no source exists, say so on the card and ask.
- [ ] When Extras main has it: build on that main, full run, review, merge, send the id to Extras and the coordinator. Behind the security work (^tw8zb5y, ^4dn9tr9). #cross-repo