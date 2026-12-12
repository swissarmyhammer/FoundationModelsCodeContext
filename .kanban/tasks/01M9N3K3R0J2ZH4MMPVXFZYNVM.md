---
assignees:
- claude-code
position_column: todo
position_ordinal: '80'
title: Remove the per-field gate and defenses against the tool's own caller
---
Coordinator (swissarmyhammer-4e) 2026-12-12, user's words: tools run IN PROCESS; no protection from rogue network calls; find and eliminate 'fake security' code. A rule sees a whole `sah` GraphQL call as ONE session lifecycle event; REMOVED in every package: the per-field gate, field marks, CodeContextGraph.executableSchema as far as it feeds the gate, DOCUMENT_TOO_LARGE handling, any refusal of an unknown caller.

WAITS for: Extras removes its gate API first and sends the names that disappear (an Extras main id). Fix against that id. Do not start before; do not run concurrently with qyba2gf (shared tree).

- [ ] Find on main what defends the `code` tool or the codeContext endpoint against its own caller (field marks, gate hints, schema-only/executableSchema feeding the gate, DOCUMENT_TOO_LARGE, caller refusals) and remove it.
- [ ] Pin the Extras id that removes the gate API; build and test green.
- [ ] Report to the coordinator: what was removed, line counts, main id. #tools