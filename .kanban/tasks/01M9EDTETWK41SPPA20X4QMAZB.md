---
assignees:
- claude-code
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: todo
position_ordinal: '8e80'
title: 'Move to Extras main d694dea: the gate''s denial is final at the direct doors for every code (GATE_CANNOT_CHECK, parse, validation)'
---
Coordinator, /tmp/sah-shared/direct-endpoint-gate.md point 4 (added 2026-12-09 22:15), and Extras (8368128: fails closed with GATE_CANNOT_CHECK; d694dea: the gate gives the endpoint's own codes for a parse and a validation failure).

Our doors (CodeContextGraph.execute / subscribe, since ^tw8zb5y afe1557) return `denial.responseJSON()` for any denial and only call the engine when `GraphQLGate.check` returns nil. On Extras 2dc506a the gate returned nil for a document it could not parse, so such a document reached the engine (which then failed to parse it). With d694dea the gate itself denies it.

- [ ] `swift package update FoundationModelsExtras` (root and IntegrationTests) only, to main d694dea or newer. Read Extras' changes since 2dc506a for anything else that breaks us.
- [ ] Confirm no door passes a denied document on to the engine for ANY code (UNKNOWN_CALLER, CHILD_RUN, PERSON_ONLY, UNMARKED_MUTATION, GATE_CANNOT_CHECK, GRAPHQL_PARSE_FAILED, GRAPHQL_VALIDATION_FAILED).
- [ ] Tests: a document the gate denies reaches no resolver (a count of resolver calls is 0) — at least for a parse failure, a validation failure (wrong field name) and UNKNOWN_CALLER, through `execute`; and `subscribe` returns the denial for them. Existing tests that expected the engine's own error for a bad document now see the gate's response: adapt them to the gate's codes and `extensions.correction`.
- [ ] Full run, review, merge to main, send the id to the coordinator, foundationmodelsacpagent-76 and Extras. #cross-repo