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
- actor: claude-code
  id: 01m9azadj1z1m27aqvzhkjr31f
  text: |-
    ### From Extras (2026-12-08)
    `searchSymbols` is the delegate of the STANDARD `search` field of the `code` group, so it must have the standard form: `query!`, `first`, `after` → `SymbolPage { items nextCursor unknownKeys }`. Add `unknownKeys` to the page type if the shared page of ^nps30rw lacks it (read how Extras' paging gives it). Check with Extras whether the extra optional argument `kind` is allowed on a standard `search`. If it is not, read the kind from the query text as a filter key.
  timestamp: 2026-12-08T14:01:03.297315+00:00
- actor: claude-code
  id: 01m9azaw7924pdcazw5ekwkv9d
  text: |-
    ### Decided with Extras (2026-12-08). This replaces the `kind` argument of the sketch.
    - `searchSymbols` is the standard `search`. Its form is `searchSymbols(query: String!, filter: String, first: Int, after: String): SymbolPage!`.
    - `kind` is a FILTER key, not an argument: `searchSymbols(query: "parse", filter: "kind:function")`. The filter uses the shared filter syntax of Extras, so the UI's one generic search can send it. Do NOT add a `kind` argument; nothing uses it yet, so there is nothing to migrate.
    - The search page needs `unknownKeys: [String!]!`, because the field takes `filter`. Example: `kindd:function` gives `unknownKeys: ["kindd"]`. Use Extras' filter parser and its `unknownKeys` handling. Do not write a new parser.
    - A page whose field takes no `filter` (for example `symbol(name:)`, `references`) needs no `unknownKeys`.
  timestamp: 2026-12-08T14:01:18.313693+00:00
- actor: claude-code
  id: 01m9b2rbcj0p0dnk3pxqmabamt
  text: |-
    ### Step 3 note (coordinator, 2026-12-08)
    The standard `search` field uses the registry's `searchPage` when the registry sends its id. `Page.init` is public (Extras c92d66f). If the registry id is not here when this card is built, build `searchSymbols` on the shared page with `unknownKeys`, and record the switch to `searchPage` as follow-up work.
  timestamp: 2026-12-08T15:01:05.554046+00:00
- actor: claude-code
  id: 01m9be6pw31p4p495kyekcz78z
  text: |-
    ### Extras "golden window" (Extras main 99f06b8), take it at the NEXT Extras pin, in ONE commit with the goldens
    At the start of this task, run `swift package update FoundationModelsExtras` (root and IntegrationTests) to 99f06b8 or later. In the same commit:
    1. Each page type gets `total: Int` (nullable). Our hand-built page is at `GraphQL/CodeContextGraphPaging.swift:35`. Give the number where it is free: symbol lookups, outline, references, implementations, grep (grep already knows the full count). Give null for `searchCode` and `duplicates` (ranked top-K, so a full count is costly). Re-record `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql`.
    2. The model form of the tool's operations becomes the SHORT form for the tool's own noun. This is an Extras change. Re-record any tool-description golden that it moves, and change no operation.
    3. The `code` group can state `countedFilters` (see ^qps3cwc).
  timestamp: 2026-12-08T18:21:10.403647+00:00
- actor: claude-code
  id: 01m9bf9xscsy6pxg529bd3prb6
  text: |-
    ### Ranker pin (registry, 2026-12-08), take it with the Extras pin at the start of this task
    FoundationModelsRanker main 0bb616b fixes `BM25Corpus.score`. It used to sum the distinct query terms in Set order, which each process seeds at random, so `HybridRanker.topMatches` (Ops/SearchCode.swift:381) could swap two near-equal chunks after a restart. It now sums the terms in the order of their first appearance. There is no API change; only the last bits of a BM25 score can change. Run `swift package update FoundationModelsRanker` to 0bb616b or later, together with the Extras update. A `searchCode` test with fixed order then gets a stable order.
  timestamp: 2026-12-08T18:40:24.364177+00:00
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