---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9n23qr9721vs9h5gfga4bx7
  text: |-
    ### finish — stuck
    - evidence: description says "HOLD: do not start until the coordinator releases the move... Change no surface code and record no schema goldens before that." No release is recorded on the card (no comments).
    - next: a human or the coordinator records the release on this card, then re-run /finish qyba2gf.
  timestamp: 2026-12-12T12:02:14.409846+00:00
- actor: claude-code
  id: 01m9n258fcq1sgypmyd7ajnz9h
  text: |-
    ### release — from the coordinator
    - evidence: cross-session message from the coordinator (swissarmyhammer-4e), 2026-12-12: "Finish it on main"; user rule: work on main, no compatibility work, a broken build is accepted, fix forward. Extras exposure (`exposure:`) is built per docs/SHARED-SURFACES.md.
    - next: /implement on main; schema goldens recorded as part of this release.
  timestamp: 2026-12-12T12:03:04.300632+00:00
- actor: claude-code
  id: 01m9n268z89x5ckm32j6yz0jnf
  text: |-
    ### finish — already implemented on main
    - evidence: step 5 merged as 42e62730 (then bb69ecc, 639b7b3 on Extras c2d9f075). Checked on main 845c76f: 25 operations each declare `exposure:` (3 .both: search code, search symbols, detect projects; 22 .graphQL); `code_search`/`code_navigation`/`code_index` appear nowhere in Sources or Tests; `CodeContextTools.make(context:graph:)` gives one `code` tool (CodeTool) and `search symbol` resolves (CodeContextToolsTests); the codeContext graph and golden SDL (Tests/.../Goldens/codeContext.graphql) exist. Handoff note written to /tmp/sah-shared/codecontext-tool-surface.md. No code written this session.
    - next: review closes the card.
  timestamp: 2026-12-12T12:03:37.576141+00:00
- actor: claude-code
  id: 01m9n2r05j56kxs868mxwfka4t
  text: |-
    ## Review Findings (2026-12-12, reading review; mcp__sah__review not used per coordinator note 95)

    Items 1-3 hold (25 exposures; one `code` tool; graph + golden). Item 4 (rule 1: same parameter names and aliases on tool op and endpoint):

    - [x] DetectProjectsOperation.swift (limit/cursor, paged) vs `projects` field: `projects(first:after:)` gives a `ProjectPage`; both cut the page with `DetectProjectsOperation.page(of:first:after:)`.
    - [x] SearchCodeOperation.swift `topK` vs `searchCode` field: `searchCode(query:topK:first:after:)`.
    - [x] SearchSymbolsOperation.swift `kind`/`maxResults` vs `searchSymbols`: the field takes `kind` and `maxResults`; the tool takes `filter`.
    - [x] GetBlastradiusOperation.swift: `paths` alias on `file`; `sha` is an alias of `scope` (working, or a commit/range); one rule (`CodeContextGraphBlastRadiusTarget.resolve`) and one call (`GetBlastradiusOperation.run`) for both.
    - [x] GetCodeActionsOperation.swift: aliases `line`/`column`; the field also takes `only`.
    - [x] maxResults gets the `first` alias in GetSymbol, GrepCode, QueryAst, GetReferences, GetImplementations (also FindDuplicates and SearchWorkspaceSymbol got `maxResults`); QueryAst has `file` (alias path).
    - [x] Field names renamed to the card's: startLsp, stopLsp, lspStatus, findDuplicates (rebuildIndex unchanged); golden SDL re-recorded.
    - [x] Fresh `swift test`: 1458 tests in 128 suites passed; only the allowed mlx-swift_Cmlx warning. Includes the new ToolEndpointParameterParityTests.
  timestamp: 2026-12-12T12:13:18.386527+00:00
- actor: claude-code
  id: 01m9n4nenqsr7k5aamv9fkhq0t
  text: |-
    ### implement — changed
    - evidence: swift test: 1458 tests, 128 suites, 0 failures; only the allowed Cmlx warning. New ToolEndpointParameterParityTests holds tool params and endpoint args together (the endpoint has no alias, so each endpoint argument is a tool name or alias; each tool parameter is an endpoint argument except named exceptions: place `symbol`, `includeSource`, callgraph `direction`, diagnostics `scope`/`sha`). The page cursor `after` is exempt for tool ops with no cursor.
    - gaps to note: no behaviour tests for the new `maxResults` caps of `find duplicates` and `search workspace_symbol`. Docs (docs/tools.md, ARCHITECTURE.md, skills) updated.
    - next: /review
  timestamp: 2026-12-12T12:46:52.087611+00:00
- actor: claude-code
  id: 01m9n598jb8jtf86kf4zkphcz4
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 48 files
    - test: green — swift test 1458 passed, 128 suites
    - commit: 3850620
    - review (reading, no sah review op): findings — see below

    ## Review Findings (2026-12-12, reading review of 3850620)
    - [x] `prefix(_:)` on a model-sent count crashes on a negative value: FindDuplicatesOperation.execute, SearchWorkspaceSymbolOperation.execute, QueryAstOperation.execute, SearchSymbolsOperation.matches(_:passing:most:) (~70-95). Reject maxResults/first < 1 with the same coded PageError (INVALID_PAGE_SIZE) as the endpoint, before any prefix; a tool test per operation for -1 and 0.
    - [x] QueryAstOperation (matches(of:inFile:), execute) and GetBlastradiusOperation.parsedTarget skip the path normalization the endpoint does (`relativePath(of:)`, CodeContextGraphSchema.swift ~754-760; INVALID_PATH). Move it into one shared helper used by both surfaces; parity tests with an absolute path and a path outside the root for both operations.
    - [x] GetBlastradiusOperation `file` (one String, alias paths) vs endpoint `paths: [String]`: make the tool parameter a list (`paths: [String]?`, aliases file, path, filePath, filename) passed to `resolve` unchanged; extend ToolEndpointParameterParityTests to compare list vs scalar shape.
    - [x] FindDuplicatesOperation `first`/`maxResults` counts groups; the endpoint `first` counts deduplicated pairs. Same spelling must mean the same thing: cap the same pair list on both (shared helper) and test that tool and field return the same count for the same `first`.
    - [x] Add behaviour tests that `maxResults` and the `first` alias cap results for find duplicates and search workspace_symbol (with the finding-1 edge cases); run swift test fresh and record counts on the card.
  timestamp: 2026-12-12T12:57:41.195806+00:00
- actor: claude-code
  id: 01m9n6bstcsax50qjasbfk72jy
  text: |-
    ### implement — changed
    - evidence: swift test fresh: 1490 tests, 129 suites, 0 failures; only the allowed mlx-swift_Cmlx "missing creator" warning. All 5 findings of the newest Review Findings comment ticked.
    - cause removed across all operations: (1) one check `CodeContextGraphPaging.requireCount` (INVALID_PAGE_SIZE for a count < 1) before every model-sent count reaches the engine or a prefix: tool maxResults of get symbol, grep code, search symbols, query ast, find duplicates (also maxPerChunk), search workspace_symbol, get references, get implementations; topK of search code; and the endpoint topK and maxPerChunk (negative reached engine prefix there too). (2) one path rule `WorkspaceRoot.sessionPath(of:)` (resolver.relativePath delegates; tools use `CodeContextToolContext.sessionPath(of:)`, `CodeContextOperating.rootDirectory` added): position ops (via ToolSupport.outcome(in:), which now hands the normalized path to the call), list symbol, get code_actions, get diagnostics scope file, query ast, find duplicates, get blastradius; ToolSupport.outcome now codes CodeContextGraphError (INVALID_PATH). (3) get blastradius takes `paths: [String]?` (aliases file, path, filePath, filename); `CodeContextGraphBlastRadiusTarget.resolve(paths:symbol:scope:in:)` normalizes and resolves for both surfaces. (4) `FindDuplicatesOperation.pairs(of:)` is the one deduplicated pair list; tool and field cap it; the tool regroups kept pairs by source chunk. (5) tests: new ToolInputGuardTests (27 tests: -1 and 0 per op, absolute/outside paths for tool and endpoint, same pair count tool vs field, workspace_symbol cap) and the list-vs-scalar shape test in ToolEndpointParameterParityTests; SearchOperationsTests blastradius payloads updated to lists.
    - schema: unchanged, golden not re-recorded (golden test passes). Docs updated: docs/tools.md, ARCHITECTURE.md. Shared parameter texts updated (file: absolute allowed; blastRadiusPaths).
    - note for review: workspace_symbol cap behaviour is tested on `SearchWorkspaceSymbolOperation.capped` with synthetic symbols, because no fake server answers workspace/symbol in the tool fixture.
    - next: /review (no commit made, tree uncommitted)
  timestamp: 2026-12-12T13:16:32.972483+00:00
- actor: claude-code
  id: 01m9n6yg9n52826tgayjy87tgs
  text: |-
    ### finish iteration 2 — findings
    - implement: changed
    - test: green — swift test 1490 passed, 129 suites
    - commit: 5dbb86b
    - review (reading): findings — 5 below

    ## Review Findings (2026-12-12, reading review of 5dbb86b)
    - [x] `get callgraph` locator path skips the shared path rule: GetCallgraphOperation.execute (47-56) and ToolCoordinates.zeroBased(locator:) (86-91) pass `parsed.filePath` unchanged. Parse with SymbolLocator.parse, run filePath through context.sessionPath(of:), let INVALID_PATH come back. Tests in ToolInputGuardTests: absolute in-folder locator equals relative; outside-root gives INVALID_PATH. Check every other op that takes a path inside another parameter (locators, globs) for the same cause.
    - [x] Endpoint `searchSymbols(maxResults:)` has no `requireCount` (CodeContextGraphResolver+Search.swift ~44-62): call CodeContextGraphPaging.requireCount first; endpoint test over counts below 1 gives INVALID_PAGE_SIZE. Audit every endpoint field with a count for the same cause.
    - [x] No test sends a bare string to `get blastradius` (`file`/`path`) — SearchOperationsTests were rewritten to lists. Add tests: `"file": "<fixture>"` and `"path": "<fixture>"` equal `"paths": [fixture]`; if decoding fails, accept a single string as a one-element list.
    - [x] `get blastradius` @Operation description and execute doc comment still describe the old single `file`; reword to `paths` (one or more paths or globs; `symbol` only with exactly one non-glob path), matching ParameterGuide.blastRadiusPaths; check docs/tools.md.
    - [x] Add absolute-in-folder-equals-relative tests for find duplicates (`file`), get code_actions (`file`) and get diagnostics (scope `file`) in ToolInputGuardTests.
  timestamp: 2026-12-12T13:26:45.813532+00:00
- actor: claude-code
  id: 01m9n7jvw0k4egdj9zc5fy1trv
  text: |-
    ### implement — changed
    - evidence: swift test fresh: 1501 tests, 129 suites, 0 failures; only the allowed mlx-swift_Cmlx "missing creator" warning. All 5 findings of the newest Review Findings comment ticked.
    - cause removed across operations: (1) path inside another param: `ToolCoordinates.zeroBased(locator:in:)` now reads the locator file with `WorkspaceRoot.sessionPath(of:)` (get callgraph); the `grep code` glob (`filePattern`) and the endpoint `grep(glob:)` read through the same rule (INVALID_PATH). Other glob/path holders (blastradius paths, diagnostics scope file, query ast, find duplicates, code_actions, position ops, list symbol) already used the rule. (2) endpoint counts: `searchSymbols(maxResults:)` calls `requireCount` first; audited topK, maxPerChunk, first (paging) all checked; depth/maxHops are clamped by the engine, minChunkBytes is a floor, not a cap. (3) bare string for blastradius `paths` (and file/path/filePath/filename): upstream `@Operation` cannot take a custom type, so `GetBlastradiusOperation.wrappingBarePaths(in:)` wraps a text into a one-element list, applied in `CodeContextGroupTool.call`/`perform` (only for op get blastradius). (4) descriptions/docs reworded to `paths`; docs/tools.md and ARCHITECTURE.md updated; guides for the callgraph locator and the grep glob say relative or absolute.
    - tests (ToolInputGuardTests): callgraph absolute==relative and outside INVALID_PATH; grep glob tool and endpoint absolute==relative and outside INVALID_PATH; endpoint searchSymbols maxResults -1/0; bare string for each paths spelling == list; absolute==relative for find duplicates, get code_actions, get diagnostics scope file. RED seen for callgraph, grep and bare-string tests before the code; endpoint searchSymbols test already passed before (the page size check inside the search caught it), the explicit requireCount is now first.
    - note: schema/golden unchanged (endpoint descriptions not touched). Tree uncommitted.
    - next: /review
  timestamp: 2026-12-12T13:37:53.024760+00:00
- actor: claude-code
  id: 01m9n8345bybs3t7q33r54cjr5
  text: |-
    ### finish iteration 3 — findings
    - implement: changed
    - test: green — swift test 1501 passed, 129 suites
    - commit: 8af8db4
    - review (reading): findings — 2 below (findings 1,2,4-code,5 of the previous round hold)

    ## Review Findings (2026-12-12, reading review of 8af8db4)
    - [x] The bare-string fix for `get blastradius` runs only inside CodeContextGroupTool (readingPaths(in:), call, perform), which never hosts that op in production (CodeTool holds only search code / search symbols / detect projects; get blastradius is `.graphQL`). A plain OperationTool over CodeContextGraph.markOperationSets (what ToolTest.fusing and withSearchTool build) still refuses a bare string. Move the fix into GetBlastradiusOperation so every OperationTool that hosts it takes a string or a list for `paths` and aliases (file, path, filePath, filename) — a decoding hook or a `paths` type that decodes String or [String] — and remove readingPaths from CodeContextGroupTool. Test through the plain withSearchTool tool with each spelling.
    - [x] GetBlastradiusOperation.namesThisOperation(_:) / normalizedSpelling(_:) re-implement the resolver's op matching (misses verbAliases/nounAliases, singular/plural, forgiving spellings). Delete them (the type-level fix makes them unnecessary); if any pre-decode step remains, use operationTool.operationDescriptor(for:)?.opString. Add tests through call(arguments:) as well as perform, with spellings "blastradius get", "get_blastradius", "Get BlastRadius".
    - [x] Check docs/tools.md and ARCHITECTURE.md for leftover `file`/`file_path` wording for blastradius (reviewer could not read them).
  timestamp: 2026-12-12T13:46:45.803741+00:00
- actor: claude-code
  id: 01m9n8h155ghce4pzn8j54datw
  text: |-
    ### implement — changed
    - evidence: swift test fresh: 1505 tests, 129 suites, 0 failures; only the allowed mlx-swift_Cmlx "missing creator" warning. All 3 findings of the newest Review Findings comment ticked.
    - cause removed: a list parameter of texts decoded only as a list. The upstream `@Operation` macro rejects a custom parameter type, and the `@Generable` init cannot be overridden, so the three operations that hold a `[String]` parameter (the list on the endpoint) drop `@Generable` and conform to `Generable` by hand, with new `ToolListParameter` (`strings(in:forProperty:)` reads a text as a list of one; `schema(of:)` builds the schema from `parameterMetadata`; `content(of:)`). Operations: get blastradius `paths` (aliases file, path, filePath, filename), grep code `languages` (extensions, langs), get code_actions `only` (kinds, actionKinds). Every OperationTool that hosts them takes both shapes through call and perform. Removed: `GetBlastradiusOperation.wrappingBarePaths`, `namesThisOperation`, `normalizedSpelling`, `pathsSpellings`, and `readingPaths` of CodeContextGroupTool (no pre-decode step, no duplicate op matching). Audit: the only `[String]?` parameters of any operation were these three; each also is a list on the endpoint.
    - tests (ToolInputGuardTests, plain withSearchTool/withNavigationTool tools): bare string == list for each paths spelling via perform and via call; op spellings "blastradius get", "get_blastradius", "Get BlastRadius" via perform and call; grep code languages and code_actions only bare vs list. RED seen first (4 tests failed with the decoding error), GREEN after.
    - docs: docs/tools.md and ARCHITECTURE.md reworded (blastradius wording was already `paths`). ARCHITECTURE.md updated for ToolListParameter. Schema/golden unchanged. Tree uncommitted.
    - next: /review
  timestamp: 2026-12-12T13:54:21.477519+00:00
- actor: wballard
  id: 01m9n9p91vfd93ajarrym96cy6
  text: '### finish — done. Reading reviews (mcp__sah__review not used, per coordinator note 95) rounds 1-6; round 6 PASS on 65eee25 (rule 1 parity, 25 exposures, one code tool, tests green: 1525 passed, 130 suites). Earlier ledger: 5dbb86b, 8af8db4, 7ee735b, 9332cfd.'
  timestamp: 2026-12-12T14:14:41.979200+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
- 01M9ASBMECZD6TWXQ65QPS3CWC
- 01M9ASBRWPB0NNE5HZRYYE7MRT
- 01M9ASBVNXHZ2ADE5Q39YPD2YH
- 01M9ASBZDE9Q1D2B1ZZJJ4QJDH
position_column: done
position_ordinal: ffc580
title: The tool surface of 2026-12-08
---
HOLD: do not start until the coordinator releases the move (after Extras and Multitool finish 'The unified namespace' in Extras `docs/SHARED-SURFACES.md`). Change no surface code and record no schema goldens before that.

Source: the user's decision of 2026-12-08, TestudoApp `features/catalog-contract.md` on `main` 1e06c3fd, section 'How a tool is offered to a model'. Each operation declares its exposure (GraphQL, tool, or both; no default). A direct tool is ONE tool for each noun with the verb as `op`. The `code` noun has three tool operations: `search code`, `search symbols`, `detect projects`. Code is a GRAPH in GraphQL: a symbol is a node; definition, references, callers and implementations are edges. Everything else is GraphQL only.

## The operations of this package and their mark

Today: 25 operations in 3 tools (`code_search`, `code_navigation`, `code_index`), mounted by ACPAgent `ToolCatalog` as the group `code_context`.

| Operation today | Mark | Note |
|---|---|---|
| search code | both | tool op `search code` of `code` |
| search symbol | both | tool op `search symbols` of `code`; `search symbol` stays an alias |
| detect projects | both | tool op `detect projects` of `code` |
| get symbol | GraphQL only | symbol node by name |
| list symbol | GraphQL only | symbols of a file node |
| get callgraph | GraphQL only | caller and callee edges |
| get blastradius | GraphQL only | query over the graph |
| grep code | GraphQL only | query |
| find duplicates | GraphQL only | query |
| query ast | GraphQL only | query |
| get definition | GraphQL only | edge `definition` |
| get type_definition | GraphQL only | edge `typeDefinition` |
| get hover | GraphQL only | field of a symbol or position |
| get references | GraphQL only | edge `references` |
| get implementations | GraphQL only | edge `implementations` |
| get code_actions | GraphQL only | field at a position |
| get rename_edits | GraphQL only | field at a position |
| get inbound_calls | GraphQL only | edge `callers` |
| search workspace_symbol | GraphQL only | query |
| get diagnostics | GraphQL only | field of a file |
| get status | GraphQL only | index status |
| get lsp_status | GraphQL only | management |
| stop lsp | GraphQL only | management (mutation) |
| start lsp | GraphQL only | management (mutation) |
| rebuild index | GraphQL only | management (mutation) |

Count: 3 both, 22 GraphQL only, 0 tool only.

## The work

- [ ] Declare the exposure of each of the 25 operations one time, with the declaration type that Extras defines.
- [ ] Replace the three tools `code_search`, `code_navigation`, `code_index` with ONE noun tool `code` whose `op` is `search code`, `search symbols`, `detect projects`. Keep `search symbol` as an alias of `search symbols`.
- [ ] Give the 22 GraphQL-only operations on the `codeContext` endpoint as a graph: symbol and file nodes; edges definition, typeDefinition, references, implementations, callers, callees; fields hover, diagnostics, codeActions, renameEdits; queries grep, findDuplicates, queryAst, blastRadius, workspaceSymbols; status, lspStatus; mutations startLsp, stopLsp, rebuildIndex. The endpoint today gives hover, definition and symbols of a file (a2e2ca6); extend it.
- [ ] Mount the endpoint under its catalog group in the unified namespace of Multitool, with the names and aliases that the design sets; old names stay as aliases (rule 3 of the contract).
- [ ] Make the three tool operations and the endpoint use the same parameter names and aliases (rule 1).
- [ ] Record the new schema goldens only after the coordinator says go.
- [ ] Tell ACPAgent (`ToolCatalog` group `code_context`, `CodeContextTools.make`) and Multitool (`MultiTool+ForgivingBindings.swift`, which names `listSymbol`, `searchSymbol`) about the change, since both consume the current tools. #cross-repo #breaking-change #tools