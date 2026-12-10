---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9en00y857589hmnkvwj58ms
  text: |-
    Research (2026-12-09, Extras checkout d694dea where `GraphQLGate.check` still defaults `nameHints: [:]`):
    - Source gate call `CodeContextGraph.gateDenial` already passes `nameHints: Self.nameHints` (landed with ^x4qmazb, commit 53fe8ce). Item 1 done before this pass.
    - Its test exists: `CodeContextGraphTests.theCorrectionOfAWrongArgumentNamesTheHintedName` runs each wrong argument through `graph.execute`. The gate validates first (`examinedFields` gives GRAPHQL_VALIDATION_FAILED with the hints) and `execute` returns the gate's denial before `api.respond`, so the correction the test reads comes from the gate.
    - Every `GraphQLGate.check` call: `CodeContextGraph.gateDenial` (Self.nameHints), `CodeContextGraphGateTests.gateResponse` (already `CodeContextGraph.nameHints`, mirrors the doors), `CodeContextGraphFieldMarksTests.theGateAllowsTheMutation` (had none). IntegrationTests has no call.
    - Every `api.respond` / `api.subscribe` call (`CodeContextGraph.execute`, `.subscribe`) already passes `nameHints: Self.nameHints`. `GraphQLCatalogGroup(...)` in CodeContextGraph+Group.swift passes it too.

    Change: `theGateAllowsTheMutation` now passes `nameHints: CodeContextGraph.nameHints`, with the reason in its doc comment: the call mirrors a door's gate except the unknown-caller rule (`false`, already explained); hints shape only the correction of a document that fails validation, so they cannot turn a denial into an allow. Chose the endpoint's hints over `[:]` so the unknown-caller rule stays the only difference from the door.

    Not verified against Extras `hints-required` 1b43b5c (no package update/edit allowed in this pass); the merge-window item covers that build.
  timestamp: 2026-12-10T00:17:34.664351+00:00
- actor: claude-code
  id: 01m9en02xjars3vs21s9g2ak2j
  text: |-
    ### implement — changed
    - evidence: 1 file — Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift. `/tmp/sah-build swift test`: 1377 tests in 119 suites passed, only the allowed mlx-swift_Cmlx "missing creator" warning. `swift format lint -s -r Sources Tests`: clean.
    - next: /review. Card items 1 and 2 ticked; the merge-window item (build on Extras main with `hints-required`, with ^ctjzsdm and ^yph8qd9) stays open.
  timestamp: 2026-12-10T00:17:36.690933+00:00
- actor: claude-code
  id: 01m9en0d8q1w2bxvhk89ywbmqt
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1377/119 passed (implement step's full run on this tree); swift format lint clean. Test-only change in the unit target; IntegrationTests has no gate call and was 25/25 on main's Sources.
    - next: commit, review HEAD~1..HEAD
  timestamp: 2026-12-10T00:17:47.287630+00:00
- actor: claude-code
  id: 01m9en1xah1bjxj2dj9a8y099n
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (5ea366b) — 0 findings, 0 confirmed, 0 refuted (7 attempted, 0 failed); 1 file reviewed (Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift), 4 .kanban/ files excluded by .reviewignore; no prior Review Findings sections
    - next: orchestrator's step — build on the Extras main with hints-required (same window as ^ctjzsdm and ^yph8qd9), full run, merge, send the id to Extras and the coordinator
  timestamp: 2026-12-10T00:18:36.497635+00:00
- actor: claude-code
  id: 01m9en26b5swy6x5vg21dam4w8
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — field-marks gate test passes nameHints (all other calls already did)
    - test: green — swift test 1377/119; lint clean
    - commit: 5ea366b (branch gate-hints)
    - review: clean — 0 findings
    - merge: to main now (builds on current Extras; ahead of hints-required). The window check (a build on the Extras main with hints-required) stays open.
  timestamp: 2026-12-10T00:18:45.733596+00:00
depends_on:
- 01M9EDTETWK41SPPA20X4QMAZB
position_column: done
position_ordinal: ffaf80
title: 'Extras `GraphQLGate.check(nameHints:)` becomes required: pass the endpoint''s hints at the direct doors'
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras branch `hints-required` 1b43b5c makes `nameHints:` a REQUIRED argument of `GraphQLGate.check`. It merges in ONE Extras window together with the field-view check (^ctjzsdm) and the ChangeLog capacity (^yph8qd9).

- [x] Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift (~244, the gate call of the direct doors added by ^tw8zb5y): pass `CodeContextGraph.nameHints` (the endpoint's own hints, so the gate's GRAPHQL_VALIDATION_FAILED correction names `path`/`column` for `file`/`character`), not `[:]`. Test it: a wrong argument name through `execute` gets the hinted correction from the gate.
- [x] Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift (~95): pass the hints the test needs (likely `CodeContextGraph.nameHints` or `[:]`, with the reason).
- [ ] Build on the Extras main that has it (same window as ^ctjzsdm and ^yph8qd9), full run, review, merge, send the id to Extras and the coordinator. #cross-repo