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
depends_on:
- 01M9ASC6WRKFSHSF3QSH4H2VMH
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: todo
position_ordinal: '8880'
title: 'Step 3 (HELD): state `exposure:` on each of the 25 operations and make the field marks from the field view'
---
HELD until the coordinator releases step 3 for this package. Needs the Extras step 1 ids: the `exposure:` argument of `@Operation`, `OperationDescriptor.exposure`, the model view and the field view (Extras `docs/SHARED-SURFACES.md` 035050d, part 1). Part of ^qyba2gf.

- [ ] `exposure: .both` on `search code`, `search symbol` (named `search symbols`; `search symbol` stays an alias), `detect projects`.
- [ ] `exposure: .graphQL` on the other 22: get symbol, list symbol, get callgraph, get blastradius, grep code, find duplicates, query ast, get definition, get type_definition, get hover, get references, get implementations, get code_actions, get rename_edits, get inbound_calls, search workspace_symbol, get diagnostics, get status, get lsp_status, stop lsp, start lsp, rebuild index.
- [ ] Make the field marks of the `codeContext` endpoint from the field view, with the op string and `facts` of each operation, so the rule gate sees each graph field.
- [ ] The model view of this package is then the one noun tool `code` with `op` = `search code`, `search symbols`, `detect projects`; Multitool generates it (step 2). Remove the hand-written tools `code_search`, `code_navigation`, `code_index` from `CodeContextTools.make` only when the coordinator releases step 5. #cross-repo #tools