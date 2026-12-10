---
assignees:
- claude-code
position_column: todo
position_ordinal: '9080'
title: 'Field marks: nested navigation fields that run `code_navigation` ops (`get inbound_calls`, `get references`, `get implementations`, `get type_definition`) have no mark'
---
Found while working ^ctjzsdm. `Position.callers` runs `get inbound_calls`; `Symbol`/`Position` `references`, `implementations` and `typeDefinition` run `get references`, `get implementations` and `get type_definition`. Each of those operations states `exposure: .graphQL`, yet no stated mark (`CodeContextGraph.markOperations`, `contentFieldOperations`, `callGraphFieldOperations` in GraphQL/CodeContextGraph+Group.swift) names them. The Extras d40bd70 check (`GraphQLCatalogGroupCheck.unfieldedOperationProblems`) only runs today with the first group-providing tool (`code_search`), so it does not flag them; a check with `code_navigation` would report each as "no field of the group code runs it".

- [ ] Confirm each field and the operation its resolver calls (GraphQL/CodeContextGraphResolver+Navigation.swift).
- [ ] Give each such field a stated mark with its operation (same mechanism as `nestedFieldOperations`), with a test in CodeContextGraphFieldMarksTests; keep the golden unchanged.
#cross-repo