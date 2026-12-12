# Architecture

## No backward compatibility

This package has not shipped, and none of the swissarmyhammer packages has. We do not keep backward compatibility, and we do not write code for it.

- When a file format or an on-disk layout changes, write and read only the new one. Do not keep a reader for the old format, and do not write migration code. Data on disk in the old format may simply stop working.
- When an API changes, change every caller in the same change, or in the packages that depend on it. Do not keep deprecated aliases, shims, or old overloads.
- Do not keep a schema version only so that an old file can still be read.

This rule holds until we ship. When we ship, this section will say what we promise from then on.

## One folder watcher, from the host

A process has one `FolderWatcher` of FolderWatch, because each watcher has its own FSEvents stream, and fseventsd can refuse a stream when there are too many. Only the host makes it; this package makes none.

- `FSEventsFileEventSource(watcher:)` takes the watcher with no default, and there is no shared watcher of this package.
- Each public initializer that takes an event source (`CodeContext`, `CodeContextManager`, `Watcher`) takes it as a required argument with no default. A caller gives `FSEventsFileEventSource(watcher:)` with the host's watcher, its own `FileEventSource`, or `nil` for no watch.
- A test gives its own watcher, or a fake source. The unit target makes no watcher of the system: its watchers get the fake service `GivenFolderEvents`. `OneFolderWatcherTests` in the `IntegrationTests` package proves with `FolderWatcher.liveSystemWatcherCount` that a context and a manager make no watcher of the system. It and `RealFSEventsWatcherTests` are children of the serialized suite `SystemFolderWatchers`, so no other watcher of the system changes the count while a test reads it.
- `git grep -n -E "FolderWatcher\(|FSEventStreamCreate" -- Sources` finds nothing.

### The exit order of the host

A host that exits (a person quits, or the last test of a run ends) stops this package first, and its `FolderWatcher` after:

1. `await manager.shutdown()` of its `CodeContextManager`, or `await context.stop()` for each `CodeContext`.
2. Then it stops its `FolderWatcher`.

After step 1 returns, no callback of this package starts work, also when FSEvents delivers a late batch or a language server sends a late notification while the process exits:

- A stopped `Watcher` ignores each event that its source still delivers, thus no debounce timer, no flush and no store write starts (`WatcherLateEventTests`). A stopped context also drops its watcher, and a nudge after the stop starts no index pass (`CodeContextLateEventTests`).
- `LSPDaemon` closes the `LspSession` of each connection that it releases (`LspSession.close()`): the session takes no notification, writes no diagnostics, and ends each diagnostics subscription (`LspSupervisorLateNotificationTests`).
- A watcher flush that began before the stop ends after the change of its current path (or after its compare of the whole workspace), and `CodeContext.stop()` returns only after that flush ended (`Watcher.stopAndWaitForFlush()`), thus no store write of the watcher runs after the stop returns (`WatcherStopDuringFlushTests`, `CodeContextLateEventTests`).
- `CodeContext.stop()` returns only after the folder watch ended, thus the `FolderWatcher` of the host has no route for the root, also when the stop overtook a `watch(_:)` that was still starting (`FileEventSubscriptionStopTests`). `FileEventSubscription` has two ways to end: `stop() async` ends the watch and waits for its end, and `cancel()` does not wait, for a `deinit`. A cancel of the caller ends the wait, and the watch then ends with no further call.

## Line numbers start at 1 at the tool boundary

Each line number and each column that the model sees or gives starts at 1. This is the same rule as the file tools of FoundationModelsMultitool. A line from `getSymbol` or `grepCode` goes directly into `files.read` and `files.edit`.

The index, tree-sitter and the language servers count from 0. Thus the engine and the public Swift types in `Ops/` use 0-based lines and UTF-16 columns, and their doc comments say "zero-based". The tools convert in one location, `Tools/ToolCoordinates.swift`:

- Each input line and column goes through `ToolCoordinates.zeroBased`. A line of 0 or less becomes line 1, and the result gets the note from `ToolCoordinates.lineNote`.
- Each tool result encodes through `OneBasedEncoder`. It adds 1 to each `Int` value whose key is in `ToolCoordinates.positionKeys`, at each depth of the result.

Rules:

- Do not convert a line or a column in an operation. Let the tool boundary do it.
- A result value that is already 1-based must not use a key in `positionKeys`, because the encoder then adds 1 a second time.
- A byte offset or a count is not a position. Do not give it a key in `positionKeys`.
- When you add a key for a line or a column, add it to `positionKeys` and to `OneBasedToolSurfaceTests`.

The `codeContext` GraphQL endpoint (`GraphQL/`) is a second boundary with the same rule: each line and each column of the endpoint starts at 1. It has no encoder, thus its resolver converts each value with `ToolCoordinates.zeroBased` and `ToolCoordinates.oneBased`. It refuses a line or a column less than 1 with `INVALID_POSITION`, and does not forgive it as a tool does.

Each list of the endpoint that comes in pages uses `GraphQL/CodeContextGraphPaging.swift`: the `<Item>Page { items nextCursor total }` type, `first` (the default is 10) and `after`, and the cursor and the errors (`INVALID_CURSOR`, `INVALID_PAGE_SIZE`) of `ListPaging` of FoundationModelsExtras. Do not write a page type or a cursor of your own.

- `total` is the count of the whole list when the count is free. A ranked top-K list (`searchCode`, `duplicates`) gives null, through `uncountedPage`.
- Each paged field gives its own `PageList`, named for the field and holding each argument that changes the set or the order of its items.
- A field that takes `filter` gives the page of `filteredPageType`, which also has `unknownKeys`. The query and the filter use the one query syntax of FoundationModelsMetadataRegistry. Do not write a filter parser. This is why the package depends on FoundationModelsMetadataRegistry.
- The standard search `searchSymbols` is the one search of the registry: `MetadataSearcher.searchPage`, with the retrieval tier only, over the catalog of each symbol of the index (`GraphQL/CodeContextGraphSymbolCatalog.swift`). The endpoint keeps one searcher for its life, and gives it the symbols again (`update(items:)`) at the first search after a newer change of the change log of the index. The page, its cursors, `unknownKeys` and `total` come from `searchPage`; the fuzzy match of a name stays in `symbol(name:)` and the tool operation `search symbols`.

The tool operations that give a list (`search code`, `search symbols` and `detect projects`) give the same page: they cut it with `CodeContextGraphPaging`, name the size `limit` and the cursor `cursor` as the tool side of `ListPaging` does (with `first` and `after` as aliases), and name each list with their op string, so a tool cursor never opens a list of the endpoint. A `PageError` is the coded answer of `ToolOutcome.coded`, the `CodedError.toolAnswer` of Extras.

## The `code` noun tool

`CodeTool` (`Tools/CodeTool.swift`) is the noun tool `code` of the unified namespace (Extras `docs/SHARED-SURFACES.md`, part 2): the three operations of the noun that a model calls directly, `search code`, `search symbols` and `detect projects`, each with the exposure `.both`. It is the one FoundationModels tool of the package: the hand-written tools `code_search`, `code_navigation` and `code_index` went at step 5 of the tool surface, and each of their other operations is only a field of the group `code`. `CodeContextTools.make(context:graph:)` gives it with the group of the host's endpoint (below); a host that mounts it under its noun (Multitool's `withOperationTool(noun:tool:)`) makes it with `CodeTool.make(context:)`, which gives no group.

## The change log of the index

`Store.indexChanges` is a `KeyedChangeLog` of FoundationModelsExtras (`IndexChangeLog`, `Index/IndexChangeLog.swift`). It is the feed of the `changes` subscription of the `codeContext` endpoint, for the trusted audience. Each id is the path of a file, relative to the workspace root, and each path of a change is a key of it.

- The log keeps the newest change of each path. A reader that is behind gets the newest change of each file, a delete included, with no `RESYNC_REQUIRED` for an older change that it missed; no number of changes bounds how far behind it can be. `RESYNC_REQUIRED` stays for a cursor that does not open, is of another log, or is after the newest change. The memory is one change for each path that the store saw.
- `CodeContext.stop()` ends each live subscription with `finishAll()`; the log stays open.

- A tree-sitter pass and an LSP batch record the files that they indexed as one change, in `changed` (`Store.recordIndexedFiles(_:)`).
- `Store.deleteFile(filePath:)` records the path in `removed` when it deleted a row. `Store.deleteFiles(atOrBelow:)` (the watcher) and `Store.deleteFiles(filePaths:)` (the reconcile) record each deleted path in `removed` of one change.
- `added` stays empty: the index does not tell a new file from a changed file.

The package does not mount the endpoint. A host makes `CodeContextGraph(context:)` and serves it.

## The group `code`

`CodeContextGraph.catalogGroup` (`GraphQL/CodeContextGraph+Group.swift`) is the group `code` of the one GraphQL namespace of a host (Extras `docs/SHARED-SURFACES.md`, "The unified namespace"). It is the one group value of the package: the marks of the endpoint come from it too.

- The form is `.graph` with changes. The standard fields are `search` (`searchSymbols`) and `cursor`, and the feed is `codeChanged` (`changes`). The group has no `list`, `show`, `diagnostics` or standard mutation. Each other root field of the endpoint is a field of the group with the same name.
- The scope is `sessionFolder`. The group gives its own endpoint for each session, and a host maps a session to the endpoint of its folder with `with(endpoint:)`.
- The group states its counted filter `""`: the `total` of `searchSymbols` is a number for each request. It states its own descriptions of `CodeQuery`, `CodeMutation` and the root field `code`.
- Each value of the group but its endpoint needs no `CodeContext`: the schema comes from the schema builder with the type of the resolver, not a resolver (`CodeContextGraphAPI.makeSchema()`), the SDL is printed from that schema, and the marks from the field views of the operation sets of the package (`derivedFieldMarks()`). `CodeContextGraph.schemaParts()` (`GraphQL/CodeContextGraphSchemaParts.swift`) gives them with no context, no index, no language server and no watcher. The public `CodeContextGraph.schemaOnlyGroup()` is the group over them with Extras' `SchemaOnlyGraphQLEndpoint`, which gets that Swift-built schema as its `executableSchema` (the gate of a host reads it, never a schema from `buildSchema(source:)`) and refuses each call with `STORE_NOT_BOUND`: a host composes its schema from it before a session exists, and binds the endpoint of a folder at the call with `with(endpoint:)`. `CodeContextGraphSchemaPartsTests` compares it with the `catalogGroup` of a live endpoint through `GraphQLSchemaOnlyGroupCheck`.
- The group only names root fields of the endpoint, thus a new or a renamed root field changes the group too. `CodeContextGraphGroupTests` compares the group with the root fields of the schema.

Each operation of the package states its exposure. `search symbols`, `search code` and `detect projects` are `.both`; each other operation is `.graphQL`, so a model does not see it, and no tool of the package fuses it. The marks of the endpoint come from the field view of the operations, with no tool: `CodeContextGraph.markOperationSets` holds each operation of the package in a set with the tool name that its marks name, `CodeContextGraph.derivedFieldMarks()` reads it with no context for both the init of a live endpoint and `schemaParts()`, and `marks(of:operationSets:)` derives a mark only from an operation of a field view, the descriptors of `OperationDescriptor.descriptors(of:)` with the exposure `.graphQL` or `.both`. Each mark names the tool `code`, the one tool of the package, so a mark names a tool that exists (`CodeContextGraphFieldMarksTests`).

`CodeContextTools.make(context:graph:)` gives the `code` tool as a `CodeContextGroupTool` (`Tools/CodeContextGroupTool.swift`): the fused tool, unchanged, with the endpoint that the host gives, which gives the group through `GraphQLCatalogGroupProviding`. It is the one tool of `make`, so a host that collects the groups of the tools gets the group one time.

- A session has one `codeContext` endpoint, and the host makes it. `make` takes it as `graph`, with no default and no overload that makes an endpoint, so the host's tunnel, its own group and the group of the tool are one endpoint: one schema, one gate schema, one set of marks and one symbol catalog. Two endpoints over one context would share the changes anyway (the change log is `context.indexChanges`), but each would build its own schema, gate schema, marks and catalog.
- `CodeContextGroupToolTests` proves that the endpoint of the group has the symbol catalog of the host's endpoint, and that a document through the group loads the catalog of the host's endpoint.

## A field of the endpoint that is a tool operation

The management fields of the endpoint are the index operations (`Tools/Index/`): `projects` is `detect projects`, `status` is `get status`, `lspStatus` is `get lsp_status`, and the mutations `startLsp`, `stopLsp` and `rebuildIndex` are `start lsp`, `stop lsp` and `rebuild index`. The names of the fields are the names of the card of the tool surface (`startLsp`, `stopLsp`, `rebuildIndex`, `lspStatus`, `findDuplicates`), and `projects` gives a `ProjectPage` with `first` and `after`, as `detect projects` gives a page with `limit` and `cursor`. Each such operation has a static `run`, which makes its engine call. The operation and the resolver of its field both call that `run`, so the field and the operation are one action, and the marks of the operation map one to one onto the field. Do not call the engine from such a resolver directly.

A field and its operation take the same parameters (rule 1 of the catalog contract). The endpoint has no alias, so each argument of a field is the name or an alias of a parameter of its operation, and each parameter of an operation is an argument of its fields, except the few that the endpoint reaches in another way (a symbol by `symbol(name:)`, the source by the `source` of a symbol, the direction by `callers` and `callees`, and a scope of files for the diagnostics by the `diagnostics` of each file). `ToolEndpointParameterParityTests` reads the executable schema and the descriptors of the operations, and holds the two lists together. Where a rule has two readers, the code is one: each path that a model sends, also a path inside a locator (`get callgraph`) or a glob (`grep code`), is read with `WorkspaceRoot.sessionPath(of:)` (`CodeContextToolContext.sessionPath(of:)` in a tool), each list parameter of texts (`paths`, `languages`, `only`) as a list or as one text with `ToolListParameter.strings(in:forProperty:)` in the decoding of its operation, and each count with `CodeContextGraphPaging.requireCount(_:)` (`INVALID_PAGE_SIZE` for a count below 1), `find duplicates` and `findDuplicates` count and cap the one list `FindDuplicatesOperation.pairs(of:)`, `get blastradius` and `blastRadius` read their files with `CodeContextGraphBlastRadiusTarget.resolve(paths:symbol:scope:in:)` and make their call with `GetBlastradiusOperation.run(target:maxHops:on:)`, `query ast` and `queryAst` keep the matches of one file with `QueryAstOperation.matches(of:inFile:)`, and `detect projects` and `projects` cut their page with `DetectProjectsOperation.page(of:first:after:)`.

The endpoint has no trust check: a valid call has full access to each query and each mutation.

## The install of a missing language server

The person's `autoInstall` setting governs each install of a missing language server, for each caller. The host states it: `LspAutoInstall.init(isEnabled:)` and the `autoInstall:` of `CodeContext`, `CodeContextManager` and `LspSupervisor` have no default, so a host that forgets the setting does not compile, and never installs by accident. When the setting is on, a start installs a missing server, whether the host's session start (`start()`), a person, or a model (through the `codeContext` endpoint) asks for it. When it is off, no start installs. An install never starts after a `shutdown()` of the supervisor began.

## Retrieval and selection

`searchCode` retrieves candidates, and then a language model selects from them. The host supplies both models. This package ships no model.

Retrieval reads three layers of the index, from the lowest to the highest:

- tree-sitter: chunks and call edges that come from the syntax tree
- LSP: symbols and call edges that come from the language servers
- search: the ranked lookup over the chunks that the two layers made

The search layer has three signals for each chunk: BM25, trigram Dice and embedding cosine. `HybridRanker` of FoundationModelsRanker fuses the three signals with RRF. `SignalWeights` sets the weight of each signal. The embedding signal is absent when the host gives no embedder.

Selection runs after retrieval:

- The host gives a required selection model: a `SelectionFactory` that returns a `SelectionConfig`. It has the same shape as the `SelectionFactory` of FoundationModelsMultitool. The host picks the model.
- `CodeContext` and `CodeContextManager` take `selection` as a required parameter. It has no `nil`, no default and no retrieval-only mode.
- `SelectionTier` of FoundationModelsRanker takes the retrieval hits and selects from them. The result is the selected hits, in the order of the model.
- An error of the factory or of the model session is the error of the call. We do not catch it, and we have no fallback.
- A search with no candidate applies no factory and calls no model.

In the traces, the selection step is the `select` span. It is a child of the `search` span, so the `search` span covers both retrieval and selection. Neither span holds the query or the text of a chunk.

Rules:

- Do not add a retrieval-only path that skips the selection model.
- Do not load a model in this package. The host owns model loading and model residency.
- `CodeContextManager.searchCode` runs the selection model one time for each search, over the merged candidates of all roots, and not one time for each root.
