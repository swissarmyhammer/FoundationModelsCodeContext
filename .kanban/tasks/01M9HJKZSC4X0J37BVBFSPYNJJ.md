---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9hjnbzq68s47jjwjrgz2py1
  text: 'Picked up. Research: `Store.init` is the only place that opens the `DatabasePool` of `kit.db`, with no `Configuration`, so the writer has GRDB''s default busy mode. Store.swift and StoreTests.swift on main are identical to 352dbeb~1, so the two hunks of 352dbeb apply verbatim. No API signature changes. Next: test hunk first (RED), then the Store.swift hunk.'
  timestamp: 2026-12-11T03:34:31.671502+00:00
- actor: claude-code
  id: 01m9hjrr927ptkqhtcx3k47tge
  text: |-
    ### implement — changed
    - evidence: 2 files — Sources/FoundationModelsCodeContext/Index/Store.swift, Tests/FoundationModelsCodeContextTests/StoreTests.swift; both have no diff against 352dbeb. RED: `aWriteWaitsForTheLockOfAnotherConnection` read busy_timeout 0, not 10000. GREEN: it passes. `swift test --force-resolved-versions`: 1412 tests in 125 suites passed, only the allowed mlx-swift_Cmlx warning. IntegrationTests package not run. Both Package.resolved files unchanged. Not committed.
    - next: /review
  timestamp: 2026-12-11T03:36:22.562550+00:00
- actor: claude-code
  id: 01m9hk0kgw04q1bz9z4mm8h5dd
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (df70776): 0 findings, 0 confirmed, 0 refuted; 7 attempted, 0 failed, 0 skipped. 2 files reviewed; 4 `.kanban/` files excluded by .reviewignore. No prior findings sections on the card.
    - next: none; moved to done
  timestamp: 2026-12-11T03:40:39.836317+00:00
- actor: claude-code
  id: 01m9hk0w5ss44bm8p8ajrb15b4
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — Store.swift, StoreTests.swift
    - test: green — 1412 unit, 25 integration, lint clean
    - commit: df70776
    - review: clean — 0 findings; card is done
  timestamp: 2026-12-11T03:40:48.697729+00:00
position_column: done
position_ordinal: ffbd80
title: Opening a `Store` fails with `database is locked` while another connection holds the lock
---
## Cause
GRDB's writer has no busy wait by default, so `Store.init` (Sources/FoundationModelsCodeContext/Index/Store.swift) fails with `SQLITE_BUSY` when another connection to the same `kit.db` briefly holds a lock (an earlier store of the root that still closes, or another process). Seen as a failure of the telemetry test.

## Fix
Already made and reviewed clean on branch `step5-old-tools` (352dbeb): the pool gets `busyMode = .timeout(10)`, the value GRDB gives each reader of a pool, with a test of the setting. Bring only that change (Store.swift and its test) to `main`; do not bring the pin changes.

## Acceptance Criteria
- [x] `main` has the writer busy wait, the same code as on the branch, so the later merge has no conflict.

## Tests
- [x] The test from 352dbeb passes on `main` and fails without the change.