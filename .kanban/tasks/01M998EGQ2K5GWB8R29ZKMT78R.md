---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m999z08ke2haxnggm7ksmjdc
  text: 'Implemented. Added `Store.deleteFiles(filePaths:)` that reuses the private `Store.deleteRows(where:arguments:)` with `file_path IN (SELECT value FROM json_each(?))`: the paths go as one JSON array argument, so a long list (an eventsLost reconcile) does not hit SQLite''s bind-parameter limit and still records exactly one `ChangedIDs(removed:)`. `Reconciler.apply` now calls it; the raw `Reconciler.deleteRows(filePaths:store:)` is removed. Tests in IndexChangeLogTests (Reconcile section): root reconcile with one missing row -> one change with that path in removed; two missing rows -> both in the first change; folder reconcile -> removed path. RED watched (cursor did not move), GREEN after the change. Full unit suite: 1181 tests passed, only the allowed mlx-swift_Cmlx warning. ARCHITECTURE.md change-log bullet updated to list the two folder/reconcile delete methods.'
  timestamp: 2026-12-07T22:28:34.707510+00:00
- actor: claude-code
  id: 01m999z1njkds80trdcdzrakqg
  text: |-
    ### implement — changed
    - evidence: 4 files — Sources/FoundationModelsCodeContext/Index/Store.swift, Sources/FoundationModelsCodeContext/Index/Reconciler.swift, Tests/FoundationModelsCodeContextTests/IndexChangeLogTests.swift, ARCHITECTURE.md; `swift test` 1181 passed
    - next: /review
  timestamp: 2026-12-07T22:28:36.146907+00:00
- actor: claude-code
  id: 01m99agdz7jwb100jc0skk39jt
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (40da010): 0 findings (7 validator passes attempted, 0 failed); 3 files reviewed; .kanban/ files and ARCHITECTURE.md not reviewed (ignore rule / no matching validator)
    - next: none — task moved to done
  timestamp: 2026-12-07T22:38:05.799801+00:00
- actor: claude-code
  id: 01m99agx6tc2djxqmrnavvvyrk
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — 4 files (Store.deleteFiles(filePaths:), Reconciler, IndexChangeLogTests, ARCHITECTURE.md)
    - test: green — swift test 1181 passed; IntegrationTests 23 passed, 0 skipped; format lint clean
    - commit: 40da010
    - review: clean — 0 findings
  timestamp: 2026-12-07T22:38:21.402777+00:00
position_column: done
position_ordinal: ff9580
title: The reconcile deletes rows without a change in indexChanges
---
Found while working ^2562b1z. `Reconciler.deleteRows(filePaths:store:)` deletes `indexed_files` rows with a raw `DELETE`, so the removed paths never reach `Store.indexChanges` (which `Store.deleteFile` and the new `Store.deleteFiles(atOrBelow:)` do record). Before ^2562b1z the reconcile ran only at `start()`. Now the watcher runs it while the context runs: on an `eventsLost` event (whole tree) and on each folder event (`Reconciler.reconcile(store:rootDirectory:folderPath:filter:)`). A subscriber of the `codeContext` GraphQL endpoint thus misses those removals.

Fix: make the reconcile delete through a Store method that records the deleted paths in `removed` of one `ChangedIDs` (for example a `Store.deleteFiles(filePaths:)` with `RETURNING`). Test: a reconcile of a tree with a row that is not on disk appends one change with that path in `removed`.