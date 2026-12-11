---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9dyw1jvxknk3t2x7amcvc51
  text: |-
    Research (on `code-tool`, rebased onto main 1d00151 → head 693ed60):
    - Part 1 is on main via ^yye7mrt: `CodeContextToolsTests.eachOperationStatesItsExposure` runs `GraphQLCatalogGroupConformance.diagnostics(group:tool:noun:)` on each of the 3 tools and expects []; CodeToolTests.eachOperationStatesItsExposure covers CodeTool's 3 ops. Full suite green after the rebase (1376 tests).
    - Extras at 6af8370 gives `GraphQLCatalogGroup.toolGuidance(operations:)` publicly (^0dsdy3k's API), but `problems(group:tool:...)` does NOT run a guidance check yet (its doc says it "joins"; the code has no guidance problem; SHARED-SURFACES.md: "The guidance line is not built yet"). So part 3 is asserted in this repo's test with `toolGuidance` directly.
    - The group `code` is a `.graph` group whose only standard operation is `search` (root `searchSymbols`, mark op `search symbols`). `toolGuidance` keys the model view by op string only, and `search symbols` is in CodeTool's model view, so `toolGuidance(operations: CodeTool's descriptors)` gives no lines today; the part-3 test guards the case where an op leaves the model view.
    - The `op` choices of CodeTool are the model forms (`search`, `search symbols`, `detect projects`), not the declared op strings, so the model-view comparison goes through `ModelOperationName.of(descriptors:inTool:)`.
  timestamp: 2026-12-09T17:50:55.579531+00:00
- actor: claude-code
  id: 01m9dz9fs34vrccjjr8w87gzy2
  text: |-
    Implementation landed (uncommitted on `code-tool`, head 693ed60), Tests/FoundationModelsCodeContextTests/CodeContextGraphTests.swift, new section "The group and the `code` noun tool":
    - `theGroupAndItsToolConform` now runs `GraphQLCatalogGroupConformance.problems(group:tool:noun:columns:)` with `graph.catalogGroup` against `CodeTool.make(context:)` (the public host path), not `code_search`.
    - `theGroupCheckGivesNoDiagnosticForTheCodeTool`: `diagnostics(group:tool:noun:)` == [] for CodeTool (part 1 for the noun tool; main's `eachOperationStatesItsExposure` covers the 3 old tools).
    - `theOpChoicesOfTheCodeToolAreItsModelView`: the `op` enum of the fused schema == the `ModelOperationName` ops of `modelOperationDescriptors`.
    - `theDescriptionOfTheCodeToolNamesEachOperationOfItsModelView`: each model-view op appears in backticks in the description.
    - `theDescriptionOfTheCodeToolHasEachLineOfTheGroupGuidance`: no line of `group.toolGuidance(operations: tool.operationDescriptors)` is missing from the description. Extras 6af8370 gives `toolGuidance` publicly, so part 3 is checked; `problems` still has no guidance check, so this test holds it until Extras folds it in.
    The tests pass with no production change (the card is test-only). Fail-ability checked by mutation, then reverted: removing `SearchSymbolsOperation` from `CodeTool.operations()` made the guidance test fail (the group's `search` became GraphQL-only, so guidance lines appeared that the description lacks); renaming "`detect projects`" to "`detect`" in the description made the model-view description test fail.
  timestamp: 2026-12-09T17:58:16.099901+00:00
- actor: claude-code
  id: 01m9dz9j3yvyyy34ncmcqmtqke
  text: |-
    ### implement — changed
    - evidence: 1 file — Tests/FoundationModelsCodeContextTests/CodeContextGraphTests.swift (+4 tests, 1 test retargeted to CodeTool, 2 helpers). `/tmp/sah-build swift test`: 1380 tests in 119 suites passed, only the allowed mlx-swift_Cmlx "missing creator" warning. code-tool rebased onto main 1d00151: new head 693ed60 (b3f8272, 2a093f9, 693ed60).
    - next: /review
  timestamp: 2026-12-09T17:58:18.494332+00:00
- actor: claude-code
  id: 01m9dzq9gpr4e32gyns038gfr8
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1380 tests in 119 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests — 23 tests in 16 suites passed, 0 failed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Package.swift — clean; the only warning is the mlx "missing creator" one CLAUDE.md allows
    - next: review
  timestamp: 2026-12-09T18:05:48.438892+00:00
- actor: claude-code
  id: 01m9e0vghw6ds5jd15zp3hqw19
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (d1721df) — 0 findings, 0 confirmed, 0 refuted; 7 validator runs attempted, 0 failed; 1 file reviewed, 2 .kanban files excluded by .reviewignore. Extras resolved locally at 96d8a91.
    - next: none — task moved to done
  timestamp: 2026-12-09T18:25:35.292687+00:00
- actor: claude-code
  id: 01m9e0vxxq8nkf7dcvmrp98s80
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — CodeContextGraphTests.swift (group check on CodeTool, model view, toolGuidance lines); code-tool rebased onto main 1d00151 → 693ed60
    - test: green — swift test 1380/119; IntegrationTests 23/16; swift format lint clean
    - commit: d1721df (branch code-tool)
    - review: clean — 0 findings, 7 runs
  timestamp: 2026-12-09T18:25:48.983472+00:00
- actor: claude-code
  id: 01m9e0wjgk9k3p42xz4ahmdnwb
  text: |-
    ### parked on main — done on branch code-tool
    - The work and the clean review are on branch `code-tool` f094776 (card in `done` there). Parked in `doing` on main so /finish does not pick it up again; it reaches `done` on main when `code-tool` merges at step 5 (^jj4qjdh), like ^w0vzrv0.
  timestamp: 2026-12-09T18:26:10.067955+00:00
- actor: claude-code
  id: 01m9f0g6qg2d3yvscx7ra557fh
  text: |-
    ### waiting in review for step 5 (coordinator, 2026-12-09)
    Reviewed clean on branch `code-tool`; merges with it at step 5 (^jj4qjdh). Held in `review` on main and on the branch so the board counts do not swing.
  timestamp: 2026-12-10T03:38:39.216091+00:00
- actor: claude-code
  id: 01m9gqcsp6esf4kp3nwqvv1cd7
  text: |-
    ### held — waits for the step 5 release (gate ^8a7xmg0)
    - Done and reviewed clean on branch `code-tool` (head 4ab88dd, green on main 19fecfa). The unchecked boxes above are checked on the branch board.
    - Moved out of `review` to `todo`, depends on ^8a7xmg0 (coordinator, 2026-12-10). At the release: merge the branch, then this card closes.
  timestamp: 2026-12-10T19:37:59.238542+00:00
depends_on:
- 01M9ASBRWPB0NNE5HZRYYE7MRT
- 01M9ASC815NC2BN75KW8A7XMG0
position_column: todo
position_ordinal: '8380'
title: 'Group check on the `code-tool` branch: exposure on each op, CodeTool''s model view, GraphQL-only guidance'
---
Split from ^9ypd2yh (2026-12-09). On `main`, the group check `theGroupAndItsToolConform` runs on the `code` group and `code_search` and passes. These parts can only hold on the `code-tool` branch, or at step 5:

- [x] Each operation states `exposure:` (^yye7mrt). On `main`, each of the 9 ops of `code_search` gets the diagnostic "does not state exposure" from `diagnostics(group:tool:noun:)`; it becomes a problem at step 4.
- [x] Run the check against the `code` noun tool (`CodeTool`), not `code_search`, and assert that the model view equals `CodeTool`'s `op` choices and description.
- [x] Assert that each line of `group.toolGuidance(operations:)` (one per GraphQL-only operation) is in the tool description. Extras' `problems` does not run this at bf71d33 (Extras ^0dsdy3k); take it when Extras gives it.

Build on the `code-tool` branch, after the exposure work. It merges at step 5 with that branch. #cross-repo #tools