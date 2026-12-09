---
assignees:
- claude-code
depends_on:
- 01M9EDTETWK41SPPA20X4QMAZB
position_column: todo
position_ordinal: '8e80'
title: 'Extras `GraphQLGate.check(nameHints:)` becomes required: pass the endpoint''s hints at the direct doors'
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras branch `hints-required` 1b43b5c makes `nameHints:` a REQUIRED argument of `GraphQLGate.check`. It merges in ONE Extras window together with the field-view check (^ctjzsdm) and the ChangeLog capacity (^yph8qd9).

- [ ] Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift (~244, the gate call of the direct doors added by ^tw8zb5y): pass `CodeContextGraph.nameHints` (the endpoint's own hints, so the gate's GRAPHQL_VALIDATION_FAILED correction names `path`/`column` for `file`/`character`), not `[:]`. Test it: a wrong argument name through `execute` gets the hinted correction from the gate.
- [ ] Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift (~95): pass the hints the test needs (likely `CodeContextGraph.nameHints` or `[:]`, with the reason).
- [ ] Build on the Extras main that has it (same window as ^ctjzsdm and ^yph8qd9), full run, review, merge, send the id to Extras and the coordinator. #cross-repo