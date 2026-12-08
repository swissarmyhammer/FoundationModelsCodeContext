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
- actor: claude-code
  id: 01m9b0tpmqgbwhy0d0neqhp58h
  text: |-
    ### Research (implement)
    - Engine ops already on `CodeContextOperating`: `resolvePosition`, `hover`, `definition`, `typeDefinition`, `references(maxResults: nil = all)`, `implementations`, `inboundCalls`, `callGraph(of:direction:maxDepth:)` (clamps depth 1...5). The index layers answer each one with no LSP, so the Greeter-style fixture can test them.
    - `CallGraphNode` has only id, name, filePath, and `CallGraphEdge` has no call site, so a Symbol and a Location cannot be built from a call graph as it is. Plan: add the 0-based `startLine` to `CallGraphNode` and the `callSites` (from `lsp_call_edges.from_ranges`, parsed by `LayeredContext.parseFromRanges`) to `CallGraphEdge`. The `get callgraph`/blast radius tool results gain these keys (additive; `startLine`/`line`/`character` are already in `positionKeys`). A node maps to the outline symbol of its file with the same start line (`listSymbols` merges every `lsp_symbols` row by file + start line, so the match exists).
    - Root of `Symbol.callers/callees`: the locator `path:startLine:startColumn`; the root is checked to start at the symbol's line, else the symbol has no edge row and the list is empty (also for `CodeContextError.notFound`).
    - `CallGraph.edges` keeps the edge that closes a cycle, in BFS order, so "each symbol once at its first, shallowest hop" = first edge for each reached node id. The root itself is given when an edge reaches it (a recursive function is its own caller at depth 1).
    - `ListPaging` needs unique ids per item: Location id = path:line:column (column kept internal).
  timestamp: 2026-12-08T14:27:25.463046+00:00
- actor: claude-code
  id: 01m9b36qgrxymmsr2amkf0bs3r
  text: |-
    ### Discovery (implement)
    - The tree-sitter layer writes NO edge for a call of a function to itself (`TSCallGraph.writeEdge` skips the self-match on purpose, port of the Rust `build_edge_for_site`). So with no LSP, `callers` of a recursive function is empty; only the LSP layer records the self edge. The recursive case is therefore tested at unit level on `CodeContextGraphResolver.firstHops(of:walking:)` with a graph that holds the self edge; the mutually recursive pair (ping/pong) is tested through the endpoint (tree-sitter writes both edges).
    - The index-layer hover at a call site does not give the callee's text (it gives the text at the line), so `Position.hover` is tested at the declaration, as the root `hover` test is.
    - `CodeContextGraphError.invalidPosition` now carries `column: Int?` because `position(path:line:)` may leave the column out.
  timestamp: 2026-12-08T15:08:56.728103+00:00
- actor: claude-code
  id: 01m9b4f7wsw9wrjcktkadn58zx
  text: |-
    ### PARKED 2026-12-08 for a break fix on main
    The implement run was stopped while its full suite waited in the queue. Its Sources/Tests changes are in `git stash` as "bxvtgrd WIP (navigation edges), parked for the Extras ListPaging fix" (8 modified + 2 new files: CodeContextGraphResolver+Navigation.swift, CodeContextGraphNavigationTests.swift). After the ListPaging fix lands on main: `git stash pop`, then adapt to the new `list:` argument, then resume /implement.
  timestamp: 2026-12-08T15:31:04.217929+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
- 01M9ASAZ17JSFK7QJRVNPS30RW
position_column: doing
position_ordinal: '8280'
title: 'Code graph: navigation edges on Symbol and Position (definition, typeDefinition, references, implementations, callers, callees, hover)'
---
Part of ^qyba2gf. Build after the File and Symbol nodes task (see depends_on) and the SDL design ^v652405. Additive to the `codeContext` endpoint.

- [ ] Query `position(path:line:column:)` → `Position`; column optional, found from the symbol on the line (as `resolvePosition` does for the tools).
- [ ] `Position` fields: `symbol`, `hover`, `definition`, `typeDefinition`, `references(first:after:includeDeclaration:)` → `LocationPage`, `implementations(first:after:)` → `LocationPage`, `callers` (from `inboundCalls`).
- [ ] The same edges on `Symbol`: `hover`, `definition`, `typeDefinition`, `references`, `implementations`, and `callers(depth:)`, `callees(depth:)` from `callGraph` → `[CallEdge { symbol depth location }]`.
- [ ] Today's root `hover` and `definition` stay and share the code of the new fields.
- [ ] Tests through the endpoint; update the schema golden (additive only). #tools