---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9b2r4h1gra53mgatzck8s8r
  text: |-
    ### RELEASED to `main` (coordinator, step 3 first half, 2026-12-08). See /tmp/sah-shared/STEP3-first-half.md.
    - Pin Extras to cd1567f or newer.
    - In the catalog test, run `GraphQLCatalogGroupConformance.problems(group:tool:noun:columns:exceptions:operations:hostMakesKey:)` on the `code` group. The old check stays beside it until step 4.
    - `exposure:` is NOT part of this task: it is ^yye7mrt, on a branch. During the move, an operation with no `exposure:` gets a diagnostic, not a failure. If the check fails on it, report that to Extras; do not add exposure here.
    - Send the `main` commit id to swissarmyhammer-f0. Send Extras each part of the type or the check that does not fit.
  timestamp: 2026-12-08T15:00:58.529014+00:00
- actor: claude-code
  id: 01m9cq5bmvebvhhrsxta1q7y8a
  text: |-
    ### Research (implement, 2026-12-09)
    - The resolved Extras checkout is bf71d33, which already holds cd1567f, so no pin move is needed. `GraphQLCatalogGroupConformance.problems(group:tool:noun:columns:exceptions:operations:hostMakesKey:filterParser:omittedInputs:)` runs: changes, shapes, presence (catalog only), the field view, tool-only fields (exposure `.tool`), verb families, extra-field names, unmarked queries and counted filters. It does NOT run the guidance check (the model view vs `toolGuidance`); its doc says that check "joins" later (Extras ^0dsdy3k).
    - The "old check" in this repo is `GraphQLEndpointConformance.problems` in `CodeContextGraphTests.theEndpointConforms`; `GraphQLCatalogConformance` is not used here. The new check goes beside it in `CodeContextGraphTests`, as the card says.
    - The tool of the group on `main` is `code_search` (`CodeContextGroupTool`, from ^qps3cwc). The group has no noun table (`group.noun == nil`), but the full check needs one. The test states the noun of the standard search: `NounAliasTable(singular: "symbol", plural: "symbols")` with columns `[.search]`, because `search` delegates to `searchSymbols` and the tool's operation is `search symbol`.
    - A probe (deleted afterwards) showed: the check gives [] on `main`. With the marks taken away it gives 17 "has no mark" problems, so the check is live. `diagnostics(group:tool:noun:)` gives 9 lines, one for each operation of code_search, all "does not state exposure" (these are diagnostics, not failures). `toolGuidance(operations:)` gives [] because, with no exposure, every operation is in the model view, so no operation is GraphQL-only.
  timestamp: 2026-12-09T06:16:57.755634+00:00
- actor: claude-code
  id: 01m9cqadwp4bnrkvnnqdhy6aww
  text: |-
    ### implement — changed
    - evidence: 1 file, Tests/FoundationModelsCodeContextTests/CodeContextGraphTests.swift. It adds the test `theGroupAndItsToolConform` and the constants `searchNoun` (`symbol`/`symbols`) and `searchColumns` (`[.search]`). The test runs the full group check, beside the old `theEndpointConforms`, on the `code` group and the tool that gives it (`code_search`), and expects []. No production change, no SDL change (the golden is byte-identical), no new operation, no exposure.
    - TDD: the check was green at once on `main`, because ^qps3cwc already made the group conform. A probe that took away the marks gave 17 problems, so the test can fail. The probe was deleted.
    - Runs, local, one each: `/tmp/sah-build-first swift test`: 1348 tests in 115 suites passed. IntegrationTests: 23 tests in 16 suites passed. `swift format lint -s -r Sources Tests`: clean. `swift build --build-tests`: ok. The only warning was the allowed mlx-swift_Cmlx one.
    - Waits for the branch (in the description, unchecked): exposure on each operation; the check against `CodeTool` with the model view equal to its `op` choices and description; the guidance lines in the tool description.
    - For Extras (fit questions, not check failures): (1) the full check needs a `NounAliasTable`, but a `.graph` group with no noun (`code`) has none, so the package picks the noun of its search (`symbol`). Should Extras give `problems(group:tool:…)` a no-noun form for a graph group, as `problems(graphGroup:)` uses `placeholderNoun`? (2) `toolGuidance` for a no-noun group writes "Code are managed through GraphQL" (items = the group name). The grammar fails for `code`. (3) The open flag from ^qps3cwc: `countedFiltersLine` says "The total of list", but a `.graph` group has no `list`.
    - next: /review
  timestamp: 2026-12-09T06:19:43.894825+00:00
- actor: claude-code
  id: 01m9cqk5rh4sb480gez49qv8aj
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (5f18496) — 0 findings (7 attempted, 0 confirmed, 1 refuted, 0 failed); 1 file reviewed, 4 .kanban/ files excluded by .reviewignore. Validator rule code-hygiene/dead-code-swift is unavailable (code-hygiene has no dead-code-swift rule; only dart/go/python/rust/typescript variants plus generic dead-code).
    - next: none — task moved to done.
  timestamp: 2026-12-09T06:24:30.481500+00:00
- actor: claude-code
  id: 01m9cqkczjykxhzgsbm78shejt
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — 1 test file (theGroupAndItsToolConform beside theEndpointConforms); branch parts split to ^8jz0csk
    - test: green — sah-build-first swift test 1348 passed; IntegrationTests 23 passed; lint clean; build ok
    - commit: 5f18496
    - review: clean — 0 findings
  timestamp: 2026-12-09T06:24:37.874996+00:00
depends_on:
- 01M9ASBMECZD6TWXQ65QPS3CWC
position_column: done
position_ordinal: ffa080
title: 'Step 3 (HELD): move the endpoint test to the Extras group check'
---
RELEASED (coordinator, step 3 first half). Part of ^qyba2gf. On `main` the catalog test runs the Extras group check beside the old check. The parts that can hold only on the `code-tool` branch, or at step 5 (exposure on each op, the check against `CodeTool` with its model view, the GraphQL-only guidance lines), moved to a card of their own: "Group check on the `code-tool` branch".

- [x] On `main`: `CodeContextGraphTests.theGroupAndItsToolConform` runs `GraphQLCatalogGroupConformance.problems(group:tool:noun:columns:)` on the `code` group and its tool `code_search`, beside the old check `theEndpointConforms`. It covers field types and inputs, the standard search shape, changes/cursor/feed, the field view, tool-only fields, verb families, extra-field names, marks and counted filters. It gives []. A probe that removed the field marks gave 17 problems.
- [x] Keep the schema golden of the endpoint (part 5: the endpoint goldens stay). It is byte-identical on `main`. #cross-repo #tools