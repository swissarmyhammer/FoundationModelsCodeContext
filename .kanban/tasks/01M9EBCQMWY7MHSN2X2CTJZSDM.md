---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9ekxmsmckdmjhvpb3zkbjkn
  text: 'Research: `Symbol.callers(depth:)` and `Symbol.callees(depth:)` (CodeContextGraphSchema.swift -> `CodeContextGraphResolver.callEdges(of:walking:depth:)`) call `operating.callGraph(...)`, i.e. `get callgraph`, at EVERY depth (depth 1 included). `Position.callers` calls `operating.inboundCalls(...)` (`get inbound_calls`) only, at depth 1, and never the walk. So no field runs two operations; the fields that run `get callgraph` are exactly `Symbol.callers` and `Symbol.callees`. The d40bd70 check (`GraphQLCatalogGroupCheck.unfieldedOperationProblems`) collects ops from the stated marks (`group.fieldMarks`, any coordinate, nested included), derived marks, and standard fields, then flags each field-view op of the checked tool (the first `OperationDescribing & GraphQLCatalogGroupProviding` = `code_search`) with none. Stated nested marks are already the mechanism for `Symbol.source` etc. (`contentFieldOperations` -> `contentMarks(of:)`), so the fix is a stated mark `get callgraph` on the two Symbol walk fields. Real tree already passes `refusesUnknownCaller:` (current Extras main has it).'
  timestamp: 2026-12-09T23:58:48.116102+00:00
- actor: claude-code
  id: 01m9emchq1szcrb1k2vcws04sj
  text: |-
    ### implement — changed
    - evidence: 2 files: Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift (new stated marks `callGraphFieldOperations` = `Symbol.callers`/`Symbol.callees` -> `get callgraph`; `nestedFieldOperations` = content + call-graph tables; `contentMarks(of:)` renamed `nestedMarks(of:)` and reads `nestedFieldOperations`), Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift (`theCallGraphFieldRunsTheWalk(coordinate:)`, 2 cases). Exposure unchanged (.graphQL); schema and golden untouched.
    - TDD: RED 2/2 cases failed (no mark); GREEN 2/2 passed.
    - Real tree (Extras pinned d694dea, an ancestor of main 9cbb447; no dependency changed): `/tmp/sah-build swift test` -> 1377 tests in 119 suites passed, only the allowed mlx-swift_Cmlx "missing creator" warning.
    - d40bd70 verification (scratch/fvf, not this tree): d40bd70 alone cannot build the current tree (`extra argument 'nameHints'`: it predates Extras main), so in the scratch extras clone a local branch `fvf-on-main` = origin/main 9cbb447 + merge of origin/field-view-fields d40bd70 (clean merge); cc clone detached at 5cd855e + this diff, Extras in edit mode. `/tmp/sah-build swift test --filter 'CodeContextGraphGroupTests|CodeContextGraphFieldMarksTests|CodeContextGraphTests'` -> 63 tests in 3 suites passed, group-check problems: NONE (log scratch/fvf/run2.log). Control: same setup with the Group.swift fix stashed -> `theGroupAndItsToolConform` fails with the one problem "The operation get callgraph states exposure .graphQL, and no field of the group code runs it. Give it a field with its mark, or state exposure: .tool." (scratch/fvf/run3.log).
    - Note: no field runs two operations: `Symbol.callers/callees` run `get callgraph` at every depth (1 included); `Position.callers` runs only `get inbound_calls`. Discovered gap filed as ^mpq3f7f (nested navigation fields' code_navigation ops have no mark; not flagged today because the check runs with `code_search` only).
    - next: /review. Second subtask (build on Extras main once d40bd70 merges, full run, merge, notify) stays open.
  timestamp: 2026-12-10T00:06:56.481597+00:00
- actor: claude-code
  id: 01m9emknvwzsybk8dvm3vntxsq
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1377 tests in 119 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests (venv PATH) — 25 tests in 18 suites passed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift — clean. Only warning: the allowed CLAUDE.md mlx-swift_Cmlx "missing creator".
    - next: review/commit
  timestamp: 2026-12-10T00:10:50.108077+00:00
- actor: claude-code
  id: 01m9emqq15p1pcwkyj8aw1s6tb
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (0376a26) — 0 findings, 0 confirmed, 0 refuted (7 attempted, 0 failed); 2 source files reviewed, 4 .kanban files ignored. Marks checked against resolvers: Symbol.callers/callees -> callEdges -> operating.callGraph at each depth (get callgraph); Position.callers -> inboundCallEdges -> operating.inboundCalls only, not in callGraphFieldOperations.
    - next: orchestrator step — when Extras main has d40bd70, build on it, full run, merge, send ids to Extras and the coordinator.
  timestamp: 2026-12-10T00:13:02.373350+00:00
- actor: claude-code
  id: 01m9emr8hwhzxpk6rnf0jf5ex5
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — Symbol.callers/callees carry the get callgraph mark (stated marks); test
    - test: green — swift test 1377/119; IntegrationTests 25/18, 0 skipped; lint clean
    - commit: 0376a26 (branch callgraph-field)
    - review: clean — 0 findings
    - d40bd70 check (scratch clone, d40bd70 merged onto Extras main 9cbb447): 0 group-check problems; control without the fix shows the one problem.
    - merge: to main now — the marks are additive and build on current Extras main, so the fix is in place before Extras' window. The last subtask (a full run on the Extras main that has d40bd70) stays open until that window.
  timestamp: 2026-12-10T00:13:20.316547+00:00
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: done
position_ordinal: ffae80
title: 'Field-view check (Extras d40bd70): `get callgraph` (.graphQL) has no field of the `code` group that runs it'
---
Extras (foundationmodelsextras-4c, 2026-12-09) adds a group-check problem on branch `field-view-fields` d40bd70 (Extras ^ewcqmbs): an operation of the field view (.graphQL/.both) that no field of the group runs (no stated mark, no derived mark, no standard field) is a problem. Run on our main 899d8c2 in a scratch clone (Extras in edit mode): ONE problem, `CodeContextGraphTests.theGroupAndItsToolConform()` (CodeContextGraphTests.swift:115) fails with:

"The operation get callgraph states exposure .graphQL, and no field of the group code runs it. Give it a field with its mark, or state exposure: .tool."

All other 21 .graphQL operations have a field. Log: scratchpad/fvf/run.log.

- [x] Find which graph fields run the call-graph walk (`Symbol.callers(depth:)` / `callees(depth:)`, `Position.callers`; the SDL sketch says depth > 1 walks the call graph, was `get callgraph`) and mark them with the `get callgraph` operation (stated or derived mark), so the field view sees a field that runs it. If no field runs it, decide with the coordinator: add the field, or state `exposure: .tool` (it is not a model op in the contract, so likely the field mark).
- [ ] When Extras main has d40bd70's check: build on it, full run, review, merge; send the id to Extras and the coordinator. Behind the security work and ^yph8qd9 is not required first. #cross-repo