---
assignees:
- claude-code
position_column: todo
position_ordinal: '80'
title: The reconcile deletes rows without a change in indexChanges
---
Found while working ^2562b1z. `Reconciler.deleteRows(filePaths:store:)` deletes `indexed_files` rows with a raw `DELETE`, so the removed paths never reach `Store.indexChanges` (which `Store.deleteFile` and the new `Store.deleteFiles(atOrBelow:)` do record). Before ^2562b1z the reconcile ran only at `start()`. Now the watcher runs it while the context runs: on an `eventsLost` event (whole tree) and on each folder event (`Reconciler.reconcile(store:rootDirectory:folderPath:filter:)`). A subscriber of the `codeContext` GraphQL endpoint thus misses those removals.

Fix: make the reconcile delete through a Store method that records the deleted paths in `removed` of one `ChangedIDs` (for example a `Store.deleteFiles(filePaths:)` with `RETURNING`). Test: a reconcile of a tree with a row that is not on disk appends one change with that path in `removed`.