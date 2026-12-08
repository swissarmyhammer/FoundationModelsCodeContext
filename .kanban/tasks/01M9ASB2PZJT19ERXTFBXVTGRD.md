---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9aseawx95ft06jefa4by116
  text: |-
    ### Coordinator changes (2026-12-08), part of this task
    - `Location` (from ^nps30rw) has `file: File!` and `symbol: Symbol`; make sure every edge here returns Locations that keep them.
    - `CallEdge` has `symbol`, `depth`, `location`, and also `file: File!`, so it is no dead end.
    - `callers(depth:)` / `callees(depth:)` stay, and the NESTED form must work: `callers { symbol { callers { symbol { qualifiedName } } } }`. The field descriptions say which form a model uses for what: nested to inspect each hop, `depth:` for the transitive set in one call.
    - Cycle rule for `depth:`: each symbol is given ONE time, at its first and shallowest hop, so a cycle ends the walk. Test a recursive and a mutually recursive pair.
  timestamp: 2026-12-08T12:18:20.189773+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
- 01M9ASAZ17JSFK7QJRVNPS30RW
position_column: todo
position_ordinal: '8380'
title: 'Code graph: navigation edges on Symbol and Position (definition, typeDefinition, references, implementations, callers, callees, hover)'
---
Part of ^qyba2gf. Build after the File and Symbol nodes task (see depends_on) and the SDL design ^v652405. Additive to the `codeContext` endpoint.

- [ ] Query `position(path:line:column:)` → `Position`; column optional, found from the symbol on the line (as `resolvePosition` does for the tools).
- [ ] `Position` fields: `symbol`, `hover`, `definition`, `typeDefinition`, `references(first:after:includeDeclaration:)` → `LocationPage`, `implementations(first:after:)` → `LocationPage`, `callers` (from `inboundCalls`).
- [ ] The same edges on `Symbol`: `hover`, `definition`, `typeDefinition`, `references`, `implementations`, and `callers(depth:)`, `callees(depth:)` from `callGraph` → `[CallEdge { symbol depth location }]`.
- [ ] Today's root `hover` and `definition` stay and share the code of the new fields.
- [ ] Tests through the endpoint; update the schema golden (additive only). #tools