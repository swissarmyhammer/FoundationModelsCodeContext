---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9hjk7f2e31ckrv5nperxpen
  text: |-
    ### review — clean
    - evidence: `review sha 352dbeb~1..352dbeb` (commit 352dbeb7dd70ffe2648ab91ef62f2f4a812487b2 on step5-old-tools): 0 findings, 0 confirmed, 1 refuted; 7 attempted, 0 failed, 0 skipped. 6 files reviewed. 2 not reviewed, no validator matched: `Package.resolved`, `IntegrationTests/Package.resolved`.
    - next: card stays in `review`, not done: its acceptance items about appending the line are still open. No code was edited.
  timestamp: 2026-12-11T03:33:21.506166+00:00
- actor: claude-code
  id: 01m9hjkst3wj1tvez8tsz95hfs
  text: |-
    ### finish iteration 1 — clean
    - implement/test: changed, green — step5-old-tools 352dbeb7dd70ffe2648ab91ef62f2f4a812487b2 pushed; 1436 unit, 25 integration
    - review: clean — 0 findings
    - line appended to /tmp/sah-shared/step5-id-round.md; coordinator and Multitool told; nothing merged into main
  timestamp: 2026-12-11T03:33:40.291594+00:00
position_column: done
position_ordinal: ffbc80
title: 'Step 5 id round: pin `step5-old-tools` to the round''s ids, one full run, push, append our line'
---
From /tmp/sah-shared/step5-id-round.md (coordinator). We are number 9.

## What
On branch `step5-old-tools` (1d7715d, already holds main): pin Extras 076bc6ae1217830d949593232675f2408560ee67, FolderWatch 0a41fca1cf1fe3766da83d92f6bca88db7461ec1 (BREAKING: new case `FolderWatchError.cancelled`), MetadataRegistry ea43b79654a34cd6a7184ff86f31f2fbf6cb7f9f. Family packages not in the round's order keep the ids of the last green run. Both Package.resolved files are tracked.

## Acceptance Criteria
- [x] One full run passes on those pins, pushed.
- [x] One line appended to the table "ids given" with every pin and the test count; coordinator told.
- [x] No merge into `main`. #cross-repo