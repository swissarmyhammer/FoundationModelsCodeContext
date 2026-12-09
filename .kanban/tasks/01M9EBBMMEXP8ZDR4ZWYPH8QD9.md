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
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: todo
position_ordinal: 8c80
title: 'Extras `ChangeLog.init(capacity:)` has no default: state the index change log''s capacity with its source'
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras branch `changelog-capacity` 044f7ef removes the default capacity 1024 of `ChangeLog.init(capacity:)` (no named source; the user's rule: no number without a source). It merges in a window the coordinator gives; until then the argument keeps its default on Extras main.

- [ ] Sources/FoundationModelsCodeContext/Index/Store.swift:107 `ChangeLog<ChangedIDs>()` (check the line; also `git grep -n "ChangeLog<"` for every other one in Sources, Tests, IntegrationTests): state a capacity, with its reason in a doc comment — how many changes a reader (a `changes(after:)` subscriber) can fall behind before it gets RESYNC_REQUIRED. Derive it from a measured or named source (for example: each entry is one index pass or one batch; how many passes can happen while a reader is away), not a guess; if no source exists, say so on the card and ask.
- [ ] When Extras main has it: build on that main, full run, review, merge, send the id to Extras and the coordinator. Behind the security work (^tw8zb5y, ^4dn9tr9). #cross-repo