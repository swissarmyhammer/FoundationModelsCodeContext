---
assignees:
- claude-code
position_column: todo
position_ordinal: '8580'
title: 'Step 5 id round: pin `step5-old-tools` to the round''s ids, one full run, push, append our line'
---
From /tmp/sah-shared/step5-id-round.md (coordinator). We are number 9.

## What
On branch `step5-old-tools` (1d7715d, already holds main): pin Extras 076bc6ae1217830d949593232675f2408560ee67, FolderWatch 0a41fca1cf1fe3766da83d92f6bca88db7461ec1 (BREAKING: new case `FolderWatchError.cancelled`), MetadataRegistry ea43b79654a34cd6a7184ff86f31f2fbf6cb7f9f. Family packages not in the round's order keep the ids of the last green run. Both Package.resolved files are tracked.

## Acceptance Criteria
- [ ] One full run passes on those pins, pushed.
- [ ] One line appended to the table "ids given" with every pin and the test count; coordinator told.
- [ ] No merge into `main`. #cross-repo