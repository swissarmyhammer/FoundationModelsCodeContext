---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9g4ez2db9jvzw8fwk8zkg7f
  text: 'Picked up on branch working-directory (34c7d1f). Pin: `swift package update FoundationModelsExtras` in the root and in IntegrationTests moved only foundationmodelsextras 2ba803a -> 7589cd8 (main) in both Package.resolved; FolderWatch 7239247 and mlx-swift 6ba624b did not move (diffed before/after). Extras log 2ba803a..7589cd8: b94e3c5 (workingDirectory: URL? required on MountSite inits, ToolContext init after personNoticeSink:, childSite), 9b6f914 (PersonNotice.Kind.notSaved; we have no switch on Kind), 9af311b (ChangeLog.dropEntries, additive), e6c54c6 (JSON null for a required parameter is no value; behavior only, the run shows whether a test leaned on it), 5a36391 (test only). git grep over Sources, Tests, IntegrationTests (not .build): the only MountSite/ToolContext/childSite constructions are RunContexts.modelRun and childRun; CodeContextToolContext(operating:) is our own type, not Extras''. Nothing in Sources reads ToolContext.workingDirectory (the graph''s folder is CodeContext.rootDirectory), so both contexts state `workingDirectory: nil` with the reason in the doc; no test that uses them needs a folder.'
  timestamp: 2026-12-10T14:07:07.341337+00:00
- actor: claude-code
  id: 01m9g4g0yaqwqcseyw5a0wrw50
  text: |-
    ### implement — changed
    - evidence: 1 file — Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift (modelRun: `workingDirectory: nil` after `personNoticeSink:`; childRun: `childSite(..., workingDirectory: nil)`; doc of each says why nil). Extras pinned to main 7589cd8 in Package.resolved and IntegrationTests/Package.resolved (both are gitignored, so the pin is local only; nothing else moved). `env -u SWIFT_BACKTRACE /tmp/sah-build swift test`: exit 0, 1396 tests in 123 suites passed, 0 failures, 0 skipped; the only warning is the allowed mlx-swift_Cmlx "missing creator" warning. The Extras null-parameter change (e6c54c6) broke no test.
    - next: /review. The third subtask (review, merge, ids to Extras and the coordinator) is still open. Per the coordinator, nothing was committed on this branch, and the IntegrationTests package was not run in this step.
  timestamp: 2026-12-10T14:07:42.026222+00:00
- actor: claude-code
  id: 01m9g4phtm8zpa8x5nmsnsa3ys
  text: |-
    ### test — green
    - evidence: on branch `working-directory`, with the uncommitted RunContexts.swift change (`workingDirectory: nil` in `modelRun()` and `childRun()`). Extras pinned at 7589cd8 in both Package.resolved. SWIFT_BACKTRACE was not set. Each command ran one time:
      - `/tmp/sah-build swift test`: exit 0. 1396 tests in 123 suites passed, 0 failed, 0 skipped.
      - `swift test --package-path IntegrationTests` with the scratchpad venv on PATH: exit 0. 25 tests in 18 suites passed, 0 failed, 0 skipped. LivePylspTests, LivePylspJediTests and LiveSourceKitTests ran.
      - `swift build`: exit 0, Build complete.
      - `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift`: exit 0, no output.
      - Warnings: only the mlx-swift_Cmlx.bundle/Contents/MacOS "missing creator" warning that CLAUDE.md allows, one in each build. No other warnings.
    - next: review
  timestamp: 2026-12-10T14:11:15.924003+00:00
- actor: claude-code
  id: 01m9g4ray0t1eddvz1s4p3dhde
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (3ef7ee0) — 0 findings, 0 confirmed, 0 refuted; 7 validator passes attempted, 0 failed; 1 file reviewed (Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift), 2 .kanban files excluded by .reviewignore
    - next: orchestrator does the last subtask (build on Extras main, full run, merge, ids to Extras and the coordinator)
  timestamp: 2026-12-10T14:12:14.400234+00:00
- actor: claude-code
  id: 01m9g4rk7ghq18zqqkbf2twggs
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — RunContexts.swift passes workingDirectory: nil (reason in docs); Extras 7589cd8
    - test: green — swift test 1396/123; IntegrationTests 25/18, 0 skipped; build; lint (no SWIFT_BACKTRACE)
    - commit: 3ef7ee0 (branch working-directory)
    - review: clean — 0 findings
    - merge: to main now (Router f67477db and Skills e8cd10a already on Extras 7589cd8, per Extras).
  timestamp: 2026-12-10T14:12:22.896506+00:00
position_column: done
position_ordinal: ffb880
title: Extras `workingDirectory:` required on MountSite / ToolContext / childSite (branch working-directory c4d09aa)
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-10). Extras branch `working-directory` c4d09aa (held for the coordinator's window): `workingDirectory: URL?` with no default on MountSite's public inits, `ToolContext(sessionID:...)` (after `personNoticeSink:`) and `childSite` (the child's own folder). `nil` where a test has no folder.

Our lines (the list /tmp/sah-shared/extras-working-directory-breaks.md also counts copies under IntegrationTests/.build/checkouts — those are Extras' own files, not ours; only these two are ours):
- [x] Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift:42 (modelRun) and :58 (childRun): state `workingDirectory:` — `nil` (the test contexts have no folder), with the reason in a comment; or the test's temp folder where a test needs one.
- [x] Check Sources and IntegrationTests (our own files, not .build) for any MountSite / ToolContext / childSite construction (git grep).
- [ ] When Extras main has it (the window): build on it, full run (no SWIFT_BACKTRACE, note 51), review, merge, ids to Extras and the coordinator. #cross-repo