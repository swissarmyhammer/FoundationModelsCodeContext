---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9asefkcyq5h7zca76t06vtg
  text: |-
    ### Coordinator changes (2026-12-08), part of this task (sent to the implementer while it runs)
    - The existing type `Location` gets `file: File!` and `symbol: Symbol` (the enclosing symbol, null when none), additively. `path` and `line` stay.
    - No dead ends in `File` or `Symbol`. No `score` anywhere.
  timestamp: 2026-12-08T12:18:25.004958+00:00
- actor: claude-code
  id: 01m9asjm8kpmrp8fc04g0ka0y5
  text: |-
    Research (implement):
    - FoundationModelsExtras already ships the paging: `Page<Item>`, `PageArguments`, `PageRequest`, `ListPaging.page(of:id:order:request:)`, `PageError` (INVALID_CURSOR, INVALID_PAGE_SIZE), `GraphQLPage` names, `ListPaging.firstText/afterText/defaultSize` (10). FoundationModelsRules `RulesGraphSchema` registers pages with `pageType(of:itemType:)`, `firstArgument`, `afterArgument` helpers — follow that pattern in one shared file `GraphQL/CodeContextGraphPaging.swift` for every later graph task.
    - Graphiti `Type` only needs `Sendable` objects, so `Symbol`/`File` objects can carry the resolver for nested fields (`Symbol.file`, `Symbol.source`, `File.symbols`, `Location.file`, `Location.symbol`).
    - No op tells if a file is in the index: add `Store.isIndexed(filePath:)` + `CodeContext.isIndexed(file:)` + `CodeContextOperating` requirement (internal; not a model tool op).
    - Language: `Languages.module(forFileExtension: Languages.normalizedFileExtension(ofPath:))?.name`.
    - Source: `getSymbol(query: qualifiedPath)` exact tier, matched by file + start line; `SymbolMatch.text` (empty for an LSP-only symbol).
    - Coordinator change (in scope): `Location` gains `file: File!` and `symbol: Symbol` (narrowest symbol holding the line, or null). No `score` field anywhere.
    - `PageError` codes join `CodeContextGraphError.codes` for conformance rule 8.
  timestamp: 2026-12-08T12:20:40.851078+00:00
- actor: claude-code
  id: 01m9ax9cbs0s3qk1wgks9mp8hj
  text: |-
    Implementation landed (TDD: store tests RED on missing `isIndexed`, 21 endpoint tests RED, then GREEN).
    - Shared paging: `GraphQL/CodeContextGraphPaging.swift` — `pageType(of:named:)`, `firstArgument`, `afterArgument`, `page(of:id:first:after:)` over Extras `ListPaging`/`Page`/`PageError` (user order, id cursor). Later graph tasks must reuse it; ARCHITECTURE.md now says so.
    - `Symbol.id` is `ToolkitID` (`ID!`), text `<path>#<qualifiedName>@<startLine>` (1-based).
    - `Symbol.source` resolves lazily: `getSymbol(qualifiedName)` matched by file + start line, `""` for an LSP-only symbol.
    - `symbol(name:)` reads the whole first matching tier (`maxResults: Int.max`) and pages it.
    - `Location.symbol` = narrowest outline symbol whose lines hold the line (`CodeContextGraphResolver.narrowestSymbol(in:holding:)`).
    - `PageError` codes added to `CodeContextGraphError.codes` (conformance rule 8).
    - Test helpers of `CodeContextGraphTests` widened from private to internal so `CodeContextGraphNodeTests.swift` extends the suite without copying them.
    - Golden re-recorded with GRAPHQL_GOLDEN_RECORD=1; the diff only adds lines.
  timestamp: 2026-12-08T13:25:32.153031+00:00
- actor: claude-code
  id: 01m9ax9f16h8d7b7f4c4hd1nbr
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build swift test` → 1205 tests in 104 suites passed, 0 failures, only the allowed mlx-swift_Cmlx warning. Files: Sources/FoundationModelsCodeContext/{CodeContext.swift, Index/Store.swift, Tools/CodeContextOperating.swift, GraphQL/CodeContextGraph.swift, GraphQL/CodeContextGraphError.swift, GraphQL/CodeContextGraphSchema.swift, GraphQL/CodeContextGraphPaging.swift (new), GraphQL/CodeContextGraphResolver+Nodes.swift (new)}, ARCHITECTURE.md, Tests/FoundationModelsCodeContextTests/{CodeContextGraphNodeTests.swift (new, 21 tests), CodeContextGraphTests.swift, StoreTests.swift (+2), Goldens/codeContext.graphql}
    - next: review
  timestamp: 2026-12-08T13:25:34.886842+00:00
- actor: claude-code
  id: 01m9ayd0gg38pe5yv056y3nwx7
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (a78955c); 6 findings — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphPaging.swift:27, Sources/FoundationModelsCodeContext/Index/Store.swift:429, Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:106, Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:250, Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:251, Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:252
    - next: implement the 6 unchecked items in `## Review Findings (2026-12-08 07:38)`; task stays in review
  timestamp: 2026-12-08T13:44:59.664985+00:00
- actor: claude-code
  id: 01m9aydgsxf52vwdcq56sgse7d
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 15 files (File/Symbol nodes, Location.file/symbol, file(path:), symbol(name:), shared paging, isIndexed)
    - test: green — swift test 1205 passed; IntegrationTests 23 passed, 0 skipped; format lint clean
    - commit: a78955c
    - review: findings — GraphQL/CodeContextGraphPaging.swift:27, Index/Store.swift:429, CodeContextGraphNodeTests.swift:106, :250, :251, :252
  timestamp: 2026-12-08T13:45:16.349702+00:00
- actor: claude-code
  id: 01m9azmbdh1m6jag08v0cgyp5j
  text: |-
    Review findings (2026-12-08 07:38) fixed, all 6:
    - Paging doc: `pageType(of itemType: Item.Type, named:)` so the `- itemType:` entry binds; the other doc entries in the file already match their internal names.
    - Duplicate query: one shared `Schema.IndexedFiles.hasRow(db:filePath:)` (in the `Schema.IndexedFiles` extension of Store.swift, beside `rows(below:)`). Both `Store.isIndexed(filePath:)` (inside `read`) and `LSPIndexWorker.isFileIndexed(db:filePath:cache:)` (inside its write transaction, keeping its memo cache) call it, so the duplicate is gone in this task, not deferred. TDD: new StoreTests test `theRowQueryFindsAFileWithARowInsideAWriteTransaction` was RED (no member `hasRow`), then GREEN.
    - Tests: `outline(of:selecting:on:)` helper next to `file(of:on:)`, used by both outline tests.
    - Magic numbers: the outline line ranges are now `greeterLines`, `greetLines`, `helperLines`. A swiftlint `no_magic_numbers` run (allowed 0, 1, -1, 100, the rule's config) over the test file reports nothing.
  timestamp: 2026-12-08T14:06:28.785838+00:00
- actor: claude-code
  id: 01m9azmdt243qyc40z0h225e5r
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build swift test` → 1206 tests in 104 suites passed, 0 failures, only the allowed mlx-swift_Cmlx warning; `swift format lint --strict` clean on touched files. Files: Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphPaging.swift, Sources/FoundationModelsCodeContext/Index/Store.swift, Sources/FoundationModelsCodeContext/Index/LSPIndexWorker.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift, Tests/FoundationModelsCodeContextTests/StoreTests.swift (+1 test)
    - next: review
  timestamp: 2026-12-08T14:06:31.234143+00:00
- actor: claude-code
  id: 01m9b0kr075sqb78hhfas7b5x2
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (de2e116): 0 findings (7 attempted, 0 failed); 5 files reviewed; all 6 prior Review Findings items checked
    - next: none; task moved to done
  timestamp: 2026-12-08T14:23:37.479980+00:00
- actor: claude-code
  id: 01m9b0m07actbsmzzf8c9z1dwb
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 5 files (doc param, IndexedFiles.hasRow shared by Store and LSPIndexWorker, outline test helper, named constants)
    - test: green — swift test 1206 passed; IntegrationTests 23 passed, 0 skipped; format lint clean
    - commit: de2e116
    - review: clean — 0 findings
  timestamp: 2026-12-08T14:23:45.898480+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
position_column: done
position_ordinal: ff9780
title: 'Code graph: File and Symbol nodes, symbol(name:), file(path:), outline and source'
---
Part of ^qyba2gf. Build after the SDL design ^v652405 (read its comment for the sketch). Additive to the `codeContext` endpoint (`Sources/FoundationModelsCodeContext/GraphQL/`): today's fields and types stay unchanged.

- [x] `File` node: `path`, `language`, `symbols` (the outline, from `listSymbols`).
- [x] Extend `Symbol` with `id` (stable: path + qualified name + start line), `qualifiedName`, `file`, `source` (from `getSymbol`).
- [x] Query `file(path:)` (null for a path that the index does not know; INVALID_PATH for a path outside the folder).
- [x] Query `symbol(name:first:after:)` → `SymbolPage { items nextCursor }`, default page 10.
- [x] The standard page shape and cursor for every page of the graph, written once and reused by the other graph tasks.
- [x] Tests through the endpoint for each field; update the schema golden `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql` (additive only: no rename of a root field). #tools
- [x] Coordinator change: `Location` gains `file: File!` and `symbol: Symbol` (the narrowest symbol that holds the line, or null); `Symbol.id` is `ID!`; no `score` field.

## Review Findings (2026-12-08 07:38)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 11 file(s) reviewed, 32 not reviewed.

> 30 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 30 file(s)

> 2 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql` — no validator matches this file

- [x] `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphPaging.swift:27` `swift/doc-parameter-naming` — The `- Parameters:` entry `itemType:` names neither the internal name nor the external label of the parameter it documents. The signature is `pageType(of _: Item.Type, named itemTypeName: String)`: the external label is `of`, and the internal name is `_`, so no `itemType` parameter exists. The entry is stale, and DocC and Xcode cannot resolve it against the declaration. Name the internal parameter so the documented key binds: `static func pageType<Item: Sendable>(of itemType: Item.Type, named itemTypeName: String)`. Keep the `- itemType:` entry as written. Alternatively, delete the `itemType` entry and leave the type parameter undocumented. Either way, the documented key must match a real internal name.
- [x] `Sources/FoundationModelsCodeContext/Index/Store.swift:429` `duplication/duplication` — The new `Store.isIndexed(filePath:)` repeats the `indexed_files` existence query that already lives in `LSPIndexWorker.isFileIndexed(db:filePath:cache:)`. Both run `SELECT EXISTS (SELECT 1 FROM indexed_files WHERE file_path = ?)` and fetch a Bool with `?? false`. Two copies of one query can drift: a change to the table, the column, or the default would have to be made twice. Extract the query into one shared static helper that takes a `Database` and a path, for example `Schema.IndexedFiles.exists(db:filePath:)` or a static on `Store`. Have `Store.isIndexed` call it inside `read`. The counterpart is outside this change, because it runs inside a write transaction and memoizes results, so it cannot call `Store.isIndexed` directly. Migrate `LSPIndexWorker.isFileIndexed` to the shared helper as a separate task.
- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:106` `reuse/reuse` — The outline lookup `try #require(try await Self.data(of: "{ symbols(path: ...) ... }", on: graph)["symbols"] as? [[String: Any]])` is written out inline. The same extraction recurs at line 118 in `eachSymbolOfAFileHasItsOwnID`. The file already has `file(of:on:)` and `symbolItems(of:on:)` for this pattern, so this near-match was not extended. Each copy repeats the query text and the cast, and a change to one of them can drift from the others. Add a helper such as `outline(of path: String, selecting selection: String, on graph:) async throws -> [[String: Any]]` next to `file(of:on:)`, and call it from both `aSymbolHasTheSameIDFromTheOutlineAndFromItsName` and `eachSymbolOfAFileHasItsOwnID`, passing the selection `name id` or `id`.
- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:250` `code-hygiene/magic-numbers-swift` — Magic numbers should be replaced by named constants.
- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:251` `code-hygiene/magic-numbers-swift` — Magic numbers should be replaced by named constants.
- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphNodeTests.swift:252` `code-hygiene/magic-numbers-swift` — Magic numbers should be replaced by named constants.