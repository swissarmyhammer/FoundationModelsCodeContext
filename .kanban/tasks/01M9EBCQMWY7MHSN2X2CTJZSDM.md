---
assignees:
- claude-code
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: todo
position_ordinal: 8d80
title: 'Field-view check (Extras d40bd70): `get callgraph` (.graphQL) has no field of the `code` group that runs it'
---
Extras (foundationmodelsextras-4c, 2026-12-09) adds a group-check problem on branch `field-view-fields` d40bd70 (Extras ^ewcqmbs): an operation of the field view (.graphQL/.both) that no field of the group runs (no stated mark, no derived mark, no standard field) is a problem. Run on our main 899d8c2 in a scratch clone (Extras in edit mode): ONE problem, `CodeContextGraphTests.theGroupAndItsToolConform()` (CodeContextGraphTests.swift:115) fails with:

"The operation get callgraph states exposure .graphQL, and no field of the group code runs it. Give it a field with its mark, or state exposure: .tool."

All other 21 .graphQL operations have a field. Log: scratchpad/fvf/run.log.

- [ ] Find which graph fields run the call-graph walk (`Symbol.callers(depth:)` / `callees(depth:)`, `Position.callers`; the SDL sketch says depth > 1 walks the call graph, was `get callgraph`) and mark them with the `get callgraph` operation (stated or derived mark), so the field view sees a field that runs it. If no field runs it, decide with the coordinator: add the field, or state `exposure: .tool` (it is not a model op in the contract, so likely the field mark).
- [ ] When Extras main has d40bd70's check: build on it, full run, review, merge; send the id to Extras and the coordinator. Behind the security work and ^yph8qd9 is not required first. #cross-repo