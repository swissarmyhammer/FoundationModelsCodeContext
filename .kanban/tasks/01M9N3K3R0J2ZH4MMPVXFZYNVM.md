---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9n4x4n6qqyaq7wcxt5k3c3j
  text: 'Coordinator 2026-12-12: use the read-only audit /tmp/sah-shared/audit/FoundationModelsCodeContext.md (17 findings, 14 unsure, ~954 lines). User''s test: a HARD-CODED worry about what a local in-process tool might be asked to do goes (field marks 257 lines, the gate feed, caller trust, "no content in a log record" 137 lines — user: "i''m ok with secrets in memory", redaction removed everywhere); a product rule or a thing a person configures stays (exclude patterns, index limits about size/speed). Decide the 14 unsure rows by that test; ask the coordinator about only one that cannot be decided. Do not wait for the Extras id for what is optional on the current pin. Closing review = reading review (no mcp__sah__review). Report lines removed and the main id. Starts after qyba2gf is done (shared tree).'
  timestamp: 2026-12-12T12:51:03.974025+00:00
position_column: todo
position_ordinal: '80'
title: Remove the per-field gate and defenses against the tool's own caller
---
Coordinator (swissarmyhammer-4e) 2026-12-12, user's words: tools run IN PROCESS; no protection from rogue network calls; find and eliminate 'fake security' code. A rule sees a whole `sah` GraphQL call as ONE session lifecycle event; REMOVED in every package: the per-field gate, field marks, CodeContextGraph.executableSchema as far as it feeds the gate, DOCUMENT_TOO_LARGE handling, any refusal of an unknown caller.

WAITS for: Extras removes its gate API first and sends the names that disappear (an Extras main id). Fix against that id. Do not start before; do not run concurrently with qyba2gf (shared tree).

- [ ] Find on main what defends the `code` tool or the codeContext endpoint against its own caller (field marks, gate hints, schema-only/executableSchema feeding the gate, DOCUMENT_TOO_LARGE, caller refusals) and remove it.
- [ ] Pin the Extras id that removes the gate API; build and test green.
- [ ] Report to the coordinator: what was removed, line counts, main id. #tools