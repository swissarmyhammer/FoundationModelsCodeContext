---
assignees:
- claude-code
position_column: todo
position_ordinal: 8b80
title: Extras `workingDirectory:` required on MountSite / ToolContext / childSite (branch working-directory c4d09aa)
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-10). Extras branch `working-directory` c4d09aa (held for the coordinator's window): `workingDirectory: URL?` with no default on MountSite's public inits, `ToolContext(sessionID:...)` (after `personNoticeSink:`) and `childSite` (the child's own folder). `nil` where a test has no folder.

Our lines (the list /tmp/sah-shared/extras-working-directory-breaks.md also counts copies under IntegrationTests/.build/checkouts — those are Extras' own files, not ours; only these two are ours):
- [ ] Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift:42 (modelRun) and :58 (childRun): state `workingDirectory:` — `nil` (the test contexts have no folder), with the reason in a comment; or the test's temp folder where a test needs one.
- [ ] Check Sources and IntegrationTests (our own files, not .build) for any MountSite / ToolContext / childSite construction (git grep).
- [ ] When Extras main has it (the window): build on it, full run (no SWIFT_BACKTRACE, note 51), review, merge, ids to Extras and the coordinator. #cross-repo