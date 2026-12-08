---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9asect3g3cyk7e6xxtha26r
  text: |-
    ### Coordinator changes (2026-12-08), part of this task
    - NO `score` in `CodeMatch`: a search gives an order and no score; the position in `items` is the rank. The same applies to every search here: no score field.
    - No dead ends: `CodeMatch`, `GrepMatch`, `AstMatch` and `BlastRadiusFile` each have `file: File!` and `symbol: Symbol` (the enclosing symbol, null when none). `Duplicate.a` / `Duplicate.b` are `CodeMatch`, so they inherit it.
    - Pages: `first`/`after`, with the shared default.
  timestamp: 2026-12-08T12:18:22.147781+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
- 01M9ASAZ17JSFK7QJRVNPS30RW
position_column: todo
position_ordinal: '8580'
title: 'Code graph: the search and analysis queries (searchCode, searchSymbols, workspaceSymbols, grep, duplicates, queryAst, blastRadius)'
---
Part of ^qyba2gf. Build after the File and Symbol nodes task (it gives the page shape and `Symbol`) and the SDL design ^v652405. Additive to the `codeContext` endpoint.

- [ ] `searchCode(query:first:after:)` → `CodeMatchPage` (the field of the tool operation `search code`, exposure both).
- [ ] `searchSymbols(query:kind:first:after:)` → `SymbolPage` (the field of the tool operation `search symbols`, exposure both).
- [ ] `workspaceSymbols(query:first:after:)` → `SymbolPage`.
- [ ] `grep(pattern:languages:glob:first:after:)` → `GrepMatchPage`.
- [ ] `duplicates(path:minSimilarity:first:after:)` → `DuplicatePage`.
- [ ] `queryAst(language:query:path:first:after:)` → `AstMatchPage` (`captures: JSON!`).
- [ ] `blastRadius(paths:symbol:scope:maxHops:)` → `BlastRadius { files symbols }`.
- [ ] Tests through the endpoint; update the schema golden (additive only). #tools