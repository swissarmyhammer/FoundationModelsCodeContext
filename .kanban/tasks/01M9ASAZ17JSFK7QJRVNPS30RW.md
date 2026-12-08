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
depends_on:
- 01M9ASA54CX26MDW8NXV652405
position_column: doing
position_ordinal: '8280'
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