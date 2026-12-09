---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9b2r7jr2rqc0qa8et6ew5z6
  text: |-
    ### Step 3 SECOND half (2026-12-08): build on a BRANCH, NOT to `main`
    - Write `exposure:` on each operation: `.both` on `search code`, `search symbols`, `detect projects`, and `.graphQL` on the other 22. `.graphQL` drops an operation from the model's tool at once, and a model has no `graphql` tool yet. So this must not reach `main` until the coordinator releases the second half.
    - An empty model view is legal (Extras 3161337, `hasModelOperations`).
    - A mark that hides an operation is also branch-only.
    - Both checks must be green on the branch. Push the branch, send its id to swissarmyhammer-f0, and wait for the release before merging.
    - This card stays behind gate ^h4h2vmh, so /finish does not take it onto `main`. Run it by hand on a branch when the graph cards and ^qps3cwc are on `main`.
  timestamp: 2026-12-08T15:01:01.656942+00:00
- actor: claude-code
  id: 01m9dqs31nhn83cjf9bvc83hfa
  text: |-
    ### Picked up 2026-12-09 on branch step3-exposure (coordinator released step 3 second half; gate ^h4h2vmh done). Scope: parts 1-3 only; part 4 waits for step 5.

    Research:
    - Extras is pinned at 6af8370, which is origin/main: no `swift package update` needed. `@Operation(exposure:)`, `OperationDescriptor.exposure/statesExposure`, `OperationDescribing.modelOperationDescriptors / fieldOperationDescriptors / hasModelOperations` are all there.
    - The field view is an instance member of `OperationDescribing` (no static form). The marks today come from `OperationDescriptor.descriptors(of: <Tool>.operations())`, the FULL list, with no tool. Plan: the graph makes the three tools over its own `operating` and builds the marks from each tool's `fieldOperationDescriptors` (also gives the tool's own descriptors, with its resolver).
    - `problems(graphGroup:)` does not read exposure; the "does not state exposure" line is `GraphQLCatalogGroupConformance.diagnostics(group:tool:noun:)`. A new test runs it on each of the three tools.
    - Rename `search symbol` -> `search symbols` (noun `symbols`). `search symbol` keeps working by the resolver's `eitherNumber` pass. The noun alias `symbols -> symbol` of code_search must go: `aliasTablesAreSafe` forbids an alias key that is a real noun, and `get symbols`/`list symbols` still resolve by the number rule.
    - Once an op is `.graphQL`, `OperationTool.call(arguments:)` gives the `graphQLOnlyOperation` corrective; `perform(_:)` still runs the full list. The tool tests that call a GraphQL-only op through `call` (ToolTest.checkEachOutput, OneBasedToolSurfaceTests, InferredPositionTests, CodeContextGroupToolTests, CodeIndexToolTests) must move to the host path or to a `.both` op.
    - docs/tools.md lists each op and alias per tool (ToolsDocumentationTests); it changes with the rename and the model view.
  timestamp: 2026-12-09T15:46:58.741700+00:00
- actor: claude-code
  id: 01m9dv7gkfpw5pmt8y3jy17bjx
  text: |-
    ### Implementation landed on branch step3-exposure (not committed, not pushed)
    - Parts 1-3 done. Part 4 stays unchecked: removing code_search/code_navigation/code_index waits for the coordinator's step 5 release.
    - Part 1/2: each of the 25 `@Operation`s states `exposure:` (.both on `search symbols`, `search code`, `detect projects`; .graphQL on the other 22). `search symbol` renamed to `search symbols` (type SearchSymbolsOperation, file moved with git mv); `search symbol` still resolves to it through the resolver's either-number pass. The code_search noun alias `symbols -> symbol` was removed: `symbols` is now a real noun (aliasTablesAreSafe), and `get symbols`/`list symbols` still resolve by number.
    - Model views now: code_search = [search symbols, search code]; code_navigation = [] (hasModelOperations false); code_index = [detect projects]. `GraphQLCatalogGroupConformance.diagnostics(group:tool:noun:)` gives no "does not state exposure" line for any tool (new test eachOperationStatesItsExposure).
    - Part 3: `CodeContextGraph.markTools(operating:)` makes the three tools over the endpoint's operations, and `marks(of:tools:)` derives each mark from `fieldOperationDescriptors` of each tool (content marks too). New test aToolOnlyOperationGivesNoMark uses a test `.tool` op (Tests/.../ToolOnlyHoverOperation.swift; it must live in a file without `import GraphQL`, whose `OperationDefinition` AST type makes the macro's protocol name ambiguous).
    - Tests that called a GraphQL-only op through the model path now use the host path `perform(_:)` (ToolTest helpers, OneBased, InferredPosition, Search/Navigation/Index tool tests). The missing-`line` test now expects the thrown `OperationError.missingRequired(["line"])`. The fused-schema tests now read the full descriptors for the shared texts, and check that the model schema has no `astQuery`. Group tool tests use `search symbols` and the noun alias `search source`.
    - Goldens/codeContext.graphql unchanged (SDL untouched). docs/tools.md, README.md and ARCHITECTURE.md describe the exposure and the field-view marks.
    - Extras stayed at 6af8370 (= its origin/main); no package update.
  timestamp: 2026-12-09T16:47:17.103803+00:00
- actor: claude-code
  id: 01m9dv7km69wcxtnp8c9rrwjrr
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build swift test` -> 1359 tests in 117 suites passed, only the allowed mlx "missing creator" warning. RED seen first: tools tests (model view, exposure diagnostics, old op) failed, marks test failed to compile without `marks(of:tools:)`. 47 files touched: 25 operation files, CodeSearchTool.swift, ToolSupport.swift, CodeContextGraph.swift, CodeContextGraph+Group.swift, CodeContextGraphResolver+Search.swift, 12 test files + new ToolOnlyHoverOperation.swift, docs/tools.md, README.md, ARCHITECTURE.md.
    - next: /review on branch step3-exposure. Part 4 (remove hand-written tools) waits for step 5. Merge only after the coordinator's release rules (both checks green, branch id to swissarmyhammer-f0).
  timestamp: 2026-12-09T16:47:20.198902+00:00
- actor: claude-code
  id: 01m9dwgvb7zfj988jjygqnybp7
  text: |-
    ### test — green
    - evidence: `/tmp/sah-build swift test` (root) — 1359 tests in 117 suites passed, 0 failed, 0 skipped; `swift test --package-path IntegrationTests` (via /tmp/sah-build, venv PATH) — 23 tests in 16 suites passed, 0 failed, 0 skipped; `swift format lint -s -r Sources Tests IntegrationTests Package.swift` exit 0, no findings. Each build printed only the allowed mlx "missing creator" warning. FolderWatch checkout still at 1d926be. No code changed, so no fix runs.
    - note: the repo has no .swiftlint.yml and `swift format lint -s` is the repo's format check; default-config swiftlint reports on untouched files too (e.g. LiveOpsCore.swift) and its trailing_comma rule is opposite to swift-format output, so it was not treated as a gate.
    - next: review
  timestamp: 2026-12-09T17:09:51.591920+00:00
depends_on:
- 01M9ASC6WRKFSHSF3QSH4H2VMH
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: doing
position_ordinal: '8480'
title: 'Step 3 (HELD): state `exposure:` on each of the 25 operations and make the field marks from the field view'
---
HELD until the coordinator releases step 3 for this package. Needs the Extras step 1 ids: the `exposure:` argument of `@Operation`, `OperationDescriptor.exposure`, the model view and the field view (Extras `docs/SHARED-SURFACES.md` 035050d, part 1). Part of ^qyba2gf.

- [x] `exposure: .both` on `search code`, `search symbol` (named `search symbols`; `search symbol` stays an alias), `detect projects`.
- [x] `exposure: .graphQL` on the other 22: get symbol, list symbol, get callgraph, get blastradius, grep code, find duplicates, query ast, get definition, get type_definition, get hover, get references, get implementations, get code_actions, get rename_edits, get inbound_calls, search workspace_symbol, get diagnostics, get status, get lsp_status, stop lsp, start lsp, rebuild index.
- [x] Make the field marks of the `codeContext` endpoint from the field view, with the op string and `facts` of each operation, so the rule gate sees each graph field.
- [ ] The model view of this package is then the one noun tool `code` with `op` = `search code`, `search symbols`, `detect projects`; Multitool generates it (step 2). Remove the hand-written tools `code_search`, `code_navigation`, `code_index` from `CodeContextTools.make` only when the coordinator releases step 5. #cross-repo #tools