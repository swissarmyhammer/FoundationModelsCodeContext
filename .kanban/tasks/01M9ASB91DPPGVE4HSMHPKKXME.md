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
- actor: claude-code
  id: 01m9bgnt18sxa9h1458m7h3z3n
  text: |-
    ### Research (implement, 2026-12-08)
    - Pins: `swift package update FoundationModelsExtras FoundationModelsRanker` at the root and in IntegrationTests resolves Extras main 376065e (after 99f06b8) and Ranker 0bb616b. NOTE: `Package.resolved` is in `.gitignore` here, so the pin itself is not in the commit; the commit holds the code and goldens that the new pins need.
    - Extras has NO filter parser. Extras says so itself (`GraphQLCatalogGroupConformance.FilterParser`: "The parser is in the metadata registry, which Extras cannot see"). The one shared parser of the filter syntax is `SearchQuery` of FoundationModelsMetadataRegistry (QUERY.md), and `SearchQuery.listPage(of:filter:order:request:list:parts:)` is the list helper that parses the filter, tests each item, pages with `ListPaging`, and fills `unknownKeys` with `Page.withUnknownKeys`. Kanban, Skills, Rules and Marketplaces already depend on it. To obey "do not write a new parser", `searchSymbols` uses `SearchQuery.listPage`, which adds FoundationModelsMetadataRegistry (and its FoundationModelsDecision) as a NEW package dependency of this package. ARCHITECTURE.md gets a note.
    - `GraphQLPage.objectType(of:itemType:)` of Extras gives a page with items, nextCursor, unknownKeys and total. `ListPaging.page` now always gives `total` (the count of the cut list). A page with `total: null` needs `Page.init(items:nextCursor:cursors:unknownKeys:total:)`.
    - `SearchSymbolMatch` and `WorkspaceSymbolInfo` have no end line and no column; they join the outline of their file by the 0-based first line (the key `SymbolOps.listSymbols` merges its layers by), as `callEdges` does.
    - Tree-sitter chunks have no start column (`ts_chunks` has none; tree-sitter outline symbols have column 0), and `ASTCapture` has byte offsets only. A UTF-16 column of a grep match on the first line of its chunk, and of an AST match, needs the text of the file.
    - `CodeContextOperating` has no fake in the tests, so a new requirement (blast radius of several paths) breaks no test double.
  timestamp: 2026-12-08T19:04:22.312744+00:00
- actor: claude-code
  id: 01m9bkt0ajzn3w9rrhqsz93567
  text: |-
    ### Implementation landed (2026-12-08)
    - Pins: Extras 376065e (past 99f06b8), Ranker 0bb616b, root and IntegrationTests. On the new pins before any code change: 1237 tests passed, and no golden moved. Our hand-built page did not change, and the tool-description goldens did not move.
    - Golden window: `total: Int` (nullable) on every page type through `CodeContextGraphPaging.pageType`. The count is free (ListPaging) for symbol, references, implementations, searchSymbols, workspaceSymbols, grep and queryAst. It is null for searchCode and duplicates (`uncountedPage`). `SymbolPage` now comes from `GraphQLPage.objectType` (`filteredPageType`), so it has `unknownKeys`. Golden re-recorded; the diff only adds lines.
    - Queries: `searchSymbols(query, filter, first, after)` uses `SearchQuery.listPage` of FoundationModelsMetadataRegistry, which is a NEW package dependency (see the research comment). `kind` is a filter key; the other keys are name, qualifiedName and path. `searchCode` gives the default top-20 with no score. The other queries are `workspaceSymbols`, `grep` (one item for each match position, with the line and UTF-16 column in the file, read from the file text), `duplicates` (each unordered pair once), `queryAst` (the span of the captures, and `captures: JSON` with 1-based positions) and `blastRadius(paths, symbol, scope, maxHops = 3)`.
    - No dead ends: `CodeMatch`, `GrepMatch` and `AstMatch` (and `Location`) share the `file`/`symbol` edges through the `CodeContextGraphPlace` protocol. `BlastRadiusFile` has `file` and `symbol` (the first symbol of the file that the walk reached).
    - Each paged field has its own `PageList`. Tests show that a searchSymbols cursor is refused by `symbol(name:)`, and that a grep cursor is refused by another pattern.
    - New codes: INVALID_PATTERN, INVALID_AST_QUERY, INVALID_TARGET, and INVALID_QUERY (from SearchQueryError). New internal `CodeContext.blastRadius(paths:maxHops:)` and its `CodeContextOperating` requirement. No tool operation was added.
    - Gotchas: in this fixture the tree-sitter index gives `greet` the kind FUNCTION, so no METHOD appears. A whole-file blast radius leaves out callers that are themselves roots. A cross-file tree-sitter call edge needs the callee file indexed first, so the test calling file is `Usage.swift`, which sorts after `Greeter.swift`.
    - Follow-up still open from the coordinator's step-3 note: switch `searchSymbols` to the registry's `searchPage` when the registry sends its id. `countedFilters` of the `code` group is left to ^qps3cwc.
  timestamp: 2026-12-08T19:59:05.554298+00:00
- actor: claude-code
  id: 01m9bkt486hnyah00dhcqa23ge
  text: |-
    ### implement — changed
    - evidence: pins Extras 376065e, Ranker 0bb616b, + new dep FoundationModelsMetadataRegistry 7b6da5a. `/tmp/sah-build-remote swift test`: 1278 tests in 107 suites passed. `--package-path IntegrationTests`: 23 tests passed. The only warning is the allowed mlx "missing creator" one. The cold baseline build also showed the mlx Metal -Wc++17-extensions warnings (^jds1j1k); the warm runs did not. `swift format lint`: clean. Local `swift build --build-tests`: complete.
    - files: Package.swift, ARCHITECTURE.md, CodeContext.swift, Tools/CodeContextOperating.swift, GraphQL/{CodeContextGraph, CodeContextGraphError, CodeContextGraphPaging, CodeContextGraphSchema, CodeContextGraphResolver+Navigation}.swift, new GraphQL/{CodeContextGraphFileText, CodeContextGraphSearchTypes, CodeContextGraphSearchSchema, CodeContextGraphResolver+Search, CodeContextGraphResolver+Analysis}.swift, Tests: CodeContextGraphTests.swift, new CodeContextGraphSearchTests.swift (38), new CodeContextGraphFileTextTests.swift (5), Goldens/codeContext.graphql
    - next: /review
  timestamp: 2026-12-08T19:59:09.574214+00:00
- actor: claude-code
  id: 01m9bkvjncewse61js4vwcskzj
  text: |-
    ### Coordinator corrections before merge (2026-12-08)
    The registry dependency is right: every catalog package has it, and the filter parser lives there by design. Two corrections:
    1. Do NOT pin registry 7b6da5a. It holds a ranking change (f0b4e98) that lost hits and that the registry REVERTED. Pin registry `main` 0dc87ee, which is the revert plus regression tests.
    2. Put the standard `search` of `searchSymbols` on the registry's `searchPage`, not `listPage`, in THIS card. `searchPage` is on registry main since d13c18c; the cursor error and `total` arrived with c9c88a9. Ask foundationmodelsmetadataregistry-3b if a detail is unclear.
    Then do the full run and the merge, and send the id to swissarmyhammer-f0.
  timestamp: 2026-12-08T19:59:57.100141+00:00
- actor: claude-code
  id: 01m9bmj8jmgymg5hh8v810y4v6
  text: |-
    ### Coordinator corrections applied (2026-12-08)
    1. Registry pin: `swift package update FoundationModelsMetadataRegistry` at the root and in IntegrationTests resolved `main` 25afcc9 (contains 0dc87ee, the revert of f0b4e98, and 1acf5ae, `SearchHit.row(noun:)`, which the registry session asked for). Package.swift keeps `branch: "main"` like the other sibling packages; `Package.resolved` is gitignored.
    2. `searchSymbols` is now on `MetadataSearcher.searchPage`, answered by foundationmodelsmetadataregistry-3b:
       - ONE long-lived searcher per endpoint (`CodeContextGraphSymbolCatalog`, an actor held by the resolver), mode `.retrieval`, `nouns: "symbols"`. It reads every symbol of the index (new internal `CodeContext.allSymbols()` / `SymbolOps.allSymbols(store:)`, a `CodeContextOperating` requirement, no tool operation) and calls `update(items:)` at the first search after a newer change-log cursor.
       - Item `CodeContextGraphCatalogSymbol`: short metadata only (name, qualifiedName, kind, path), id = the stable Symbol id, renderBlock = qualifiedName, renderBody nil. It holds `SymbolLocation`, not a graph Symbol, so no retain cycle through the resolver.
       - `list: PageList("searchSymbols")` (one folder per endpoint). The query and the filter are parsed with `SearchQuery`; the old `listParts` and the `listPage` path are gone.
       - Behavior change (the registry standard): a one-letter word finds only an equal word, so query "e" finds nothing; an empty query is INVALID_QUERY; field terms in the query work (`query: "kind:type"`). The fuzzy match stays in `symbol(name:)` and the tool op `search symbol`.
       - SDL: types unchanged. Only two descriptions of `searchSymbols` changed: the field description, and the `query` argument now uses `SearchQuery.syntaxSummary`. Golden re-recorded.
       - Tests: the "e"-based searchSymbols tests now use `path:Greeter.swift` (no plain word). New: one-letter word finds nothing, kind term in the query, empty query INVALID_QUERY, a cursor of one query refused by another, a symbol added to the index after an earlier search is found (catalog update).
    - Gotcha: `rebuildIndex` re-marks known files only; a test that adds a symbol must change an indexed file, not add a new one.
  timestamp: 2026-12-08T20:12:20.436161+00:00
- actor: claude-code
  id: 01m9bmt5r0r7ea0y62vq6x1k21
  text: |-
    ### implement — changed
    - evidence: registry pinned at main 25afcc9 (root and IntegrationTests; contains 0dc87ee and 1acf5ae). `/tmp/sah-build-remote swift test`: 1283 tests in 107 suites passed. `/tmp/sah-build-remote swift test --package-path IntegrationTests`: 23 tests in 16 suites passed. Both runs show only the allowed mlx "missing creator" warning; no -Wc++17-extensions warnings (warm). `swift format lint -s -r Sources Tests`: clean. Local `/tmp/sah-build swift build --build-tests`: complete, only the allowed warning.
    - files: new GraphQL/CodeContextGraphSymbolCatalog.swift; GraphQL/CodeContextGraphResolver+Search.swift, CodeContextGraphSchema.swift (resolver `symbolCatalog`, `CodeContextGraphSymbol.stableID(of:)`), CodeContextGraphSearchSchema.swift, CodeContextGraphSearchTypes.swift (`listParts` gone), CodeContextGraphError.swift, CodeContextGraph.swift (docs); Ops/SymbolOps.swift (`allSymbols(store:)`, shared `location(of:)`); CodeContext.swift (`allSymbols()`); Tools/CodeContextOperating.swift; ARCHITECTURE.md; Tests/CodeContextGraphSearchTests.swift; Goldens/codeContext.graphql (two descriptions of `searchSymbols` only).
    - next: /review
  timestamp: 2026-12-08T20:16:39.680885+00:00
- actor: claude-code
  id: 01m9bnesg06d3bxqs7apmmmgrv
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (efae9ef); 3 findings (3 confirmed, 1 refuted, 21 attempted, 0 failed) — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphSearchTypes.swift:230, Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphSymbolCatalog.swift:48, Tests/FoundationModelsCodeContextTests/CodeContextGraphSearchTests.swift:577. `code-hygiene/dead-code-swift` unavailable (known tool fault, escalated by coordinator); engine fell back to the AI `dead-code` rule.
    - next: implement the 3 open items in the 2026-12-08 14:20 Review Findings section; task stays in review.
  timestamp: 2026-12-08T20:27:55.264111+00:00
- actor: claude-code
  id: 01m9bnf8awa4s2q2ezabjq6z8c
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 20 files (7 queries, total on pages, registry dep, then registry 25afcc9 + searchSymbols on searchPage with a long-lived catalog)
    - test: green — remote swift test 1283 passed; remote IntegrationTests 23 passed, 0 skipped; lint clean; local build --build-tests ok
    - commit: efae9ef
    - review: findings — GraphQL/CodeContextGraphSearchTypes.swift:230, GraphQL/CodeContextGraphSymbolCatalog.swift:48, CodeContextGraphSearchTests.swift:577
  timestamp: 2026-12-08T20:28:10.460697+00:00
- actor: claude-code
  id: 01m9bnmjccvygkxy9vtkrxn4qh
  text: |-
    ### Review findings 2026-12-08 14:20 — work (implement)
    - File edge: SEVEN object types have a `file: File!` edge (Location, Symbol, CallEdge, CodeMatch, GrepMatch, AstMatch, BlastRadiusFile), and three of them (Symbol, CallEdge, BlastRadiusFile) each had their own `file(context:arguments:)` body. New protocol `CodeContextGraphFileEdge` (path + resolver) in CodeContextGraphSearchTypes.swift holds the one body; `CodeContextGraphPlace` refines it (adds only `anchorLine`); Symbol, CallEdge (computed `path`/`resolver` from its `location`) and BlastRadiusFile conform. No schema change: Graphiti binds the same `Type.file` method.
    - Doc: `renderBody(from block: String)`; the other doc keys of CodeContextGraphSymbolCatalog.swift (`symbol`, `cursor`, `symbols`) already match internal names.
    - Tests: one shared setup `CodeContextGraphTests.withGraph(files:committed:embeddingDimension:_:)` (new `GraphFixtureFile`, `GraphWorkspace { root, commit }`); `withGraph(source:file:...)` calls it. `withCopiesGraph` and `withGitGraph` are deleted; the search tests pass fixture data (`copiesFiles`, `callerFiles`) to the shared helper. The search file's own `embeddingDimension` constant is gone (the shared default is the same 8).
  timestamp: 2026-12-08T20:31:04.588456+00:00
- actor: claude-code
  id: 01m9bp35gfd0g5cjpnqh702hc8
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build-remote swift test`: 1283 tests in 107 suites passed, only the allowed mlx "missing creator" warning. `/tmp/sah-build-remote swift test --package-path IntegrationTests`: cold run 23 tests in 16 suites passed, but printed 117 mlx Metal -Wc++17-extensions warnings (^jds1j1k) and no other warning; warm rerun 23 tests in 16 suites passed, only the allowed warning. `swift format lint -s -r Sources Tests`: clean. Local `/tmp/sah-build swift build --build-tests`: Build complete, only the allowed warning. Schema golden unchanged; no model-tool operation added.
    - files: Sources/FoundationModelsCodeContext/GraphQL/{CodeContextGraphSearchTypes, CodeContextGraphSchema, CodeContextGraphSymbolCatalog}.swift; Tests/FoundationModelsCodeContextTests/{CodeContextGraphTests, CodeContextGraphSearchTests}.swift. All 3 findings of 2026-12-08 14:20 checked.
    - next: /review
  timestamp: 2026-12-08T20:39:02.927304+00:00
- actor: claude-code
  id: 01m9br2hkqyqyg83nb7s64hk5x
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (8847eed) — 0 findings (confirmed 0, refuted 0, attempted 7, failed 0, skipped 0); 5 files reviewed, 2 .kanban/ files excluded by .reviewignore. All 3 prior findings (2026-12-08 14:20) are checked. code-hygiene/dead-code-swift is unavailable (known tool fault); the engine falls back to the AI dead-code rule.
    - next: task moved to done
  timestamp: 2026-12-08T21:13:39.703320+00:00
- actor: claude-code
  id: 01m9br2y3dk2cprpmcpx7dvawc
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 5 files (CodeContextGraphFileEdge for every place type, renderBody doc name, one withGraph(files:committed:) setup)
    - test: green — remote swift test 1283 passed; remote IntegrationTests 23 passed, 0 skipped; lint clean; local build ok
    - commit: 8847eed
    - review: clean — 0 findings (dead-code-swift unavailable, the known tool fault)
  timestamp: 2026-12-08T21:13:52.493142+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
- 01M9ASAZ17JSFK7QJRVNPS30RW
position_column: done
position_ordinal: ff9980
title: 'Code graph: the search and analysis queries (searchCode, searchSymbols, workspaceSymbols, grep, duplicates, queryAst, blastRadius)'
---
Part of ^qyba2gf. Build after the File and Symbol nodes task (it gives the page shape and `Symbol`) and the SDL design ^v652405. Additive to the `codeContext` endpoint.

- [x] `searchCode(query:first:after:)` → `CodeMatchPage` (the field of the tool operation `search code`, exposure both).
- [x] `searchSymbols(query:filter:first:after:)` → `SymbolPage` (the field of the tool operation `search symbols`, exposure both; `kind` is a filter key, per the comments).
- [x] `workspaceSymbols(query:first:after:)` → `SymbolPage`.
- [x] `grep(pattern:languages:glob:first:after:)` → `GrepMatchPage`.
- [x] `duplicates(path:minSimilarity:first:after:)` → `DuplicatePage`.
- [x] `queryAst(language:query:path:first:after:)` → `AstMatchPage` (`captures: JSON!`).
- [x] `blastRadius(paths:symbol:scope:maxHops:)` → `BlastRadius { files symbols }`.
- [x] Tests through the endpoint; update the schema golden (additive only). #tools

## Review Findings (2026-12-08 14:20)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 18 file(s) reviewed, 8 not reviewed.

> 6 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 6 file(s)

> 2 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql` — no validator matches this file

- [x] `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphSearchTypes.swift:230` `reuse/reuse` — `CodeContextGraphBlastRadiusFile.file(context:arguments:)` reimplements the `file` edge that `CodeContextGraphPlace` already provides. Both build `CodeContextGraphFile(path:resolver:)` from the same two fields. The two copies can drift apart, for example if the edge later gains a check or a cache. `BlastRadiusFile` does not conform to `CodeContextGraphPlace` only because it has no `anchorLine`, so the shared body is not reachable from it. Move the file edge into a small shared helper, for example a `CodeContextGraphFileEdge` protocol with only `path` and `resolver` requirements. Have `CodeContextGraphPlace` and `CodeContextGraphBlastRadiusFile` both conform to it, so `file(context:arguments:)` is written once. Alternatively, add a static `CodeContextGraphFile.edge(path:resolver:)` factory that all three call sites use.
- [x] `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphSymbolCatalog.swift:48` `swift/doc-parameter-naming` — The doc entry `- Parameter block:` names a parameter that `renderBody(from _: String)` does not have. The external label is `from` and the internal name is `_`, so `block` matches neither. The doc key is therefore unresolvable by DocC and Xcode, and the stale name is the defect this rule flags. Give the parameter an internal name and keep the doc key that matches it: `func renderBody(from block: String) -> String?`. The `- Parameter block:` entry then resolves against the internal name, and the `from` label stays at the call site.
- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphSearchTests.swift:577` `reuse/reuse` — `withCopiesGraph` repeats the temporary-workspace, write, `ToolTest.withStartedContext` and `CodeContextGraph(context:)` setup that `withGitGraph` (line 593) already performs, and that `CodeContextGraphTests.withGraph` performs. The only difference is the git fixture. Instead of extending the shared setup with a parameter, it is written out again. Give `withGitGraph` (or a shared helper) a parameter for the files to write and a flag for git setup, and have `withCopiesGraph` call it. The helper then holds the setup once, and each test keeps only its fixture data.
