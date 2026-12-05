---
assignees:
- claude-code
position_column: done
position_ordinal: ff9380
title: The codeContext GraphQL endpoint gives hover, definition and symbols of a file
---
The File inspector of OpenTestudo (D131) shows code intelligence for a read-only file: the hover text, go to definition, and the symbols of the file. The app reads all data through the GraphQL tunnel of the agent. Thus the code context must be a GraphQL endpoint. EditorKit makes the viewer side (EK-9).

## Change
- `CodeContextGraph`: a read-only `GraphQLEndpoint` with the name `codeContext`, version `1` and the scope `sessionFolder`, over one `CodeContext`. It follows the conventions of D115 (EXTRAS-9). It has no `Mutation` type.
- `Query.hover(path, line, column)` gives the hover text at a position, or `null` when no layer has data.
- `Query.definition(path, line, column)` gives the path and the line of each definition at a position.
- `Query.symbols(path)` gives the symbols of a file: name, kind, start line and end line, in source order.
- Each line and each column starts at 1, as at the tool boundary. A path is relative to the session folder, or absolute in the folder. Other paths give `INVALID_PATH`. A line or a column under 1 gives `INVALID_POSITION`.
- `Query.cursor` and `Subscription.changes(after:)` (rule 9) give the changes of the index. Each id is the path of a file. A tree-sitter pass and an LSP batch record the files that they index in `changed`. A delete of the row of a file records the path in `removed`. The index does not tell a new file from a changed file, thus `added` stays empty.
- Aliases: `getHover`, `getDefinition`, `goToDefinition`, `listSymbols`, `documentSymbols`, `codeContextChanges`, and `file` and `filePath` for `path`, `character` for `column`.
- The agent does not mount the endpoint in this change. A later change mounts it in the `open` mode only.

## Acceptance
- [x] `GraphQLEndpointConformance` gives no problem, with no exception (`CodeContextGraphTests.theEndpointConforms`).
- [x] The schema matches the golden file `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql`, and each part of the schema has a description.
- [x] Unit tests for hover, definition, symbols, the refusals and the changes (`CodeContextGraphTests`: 16 tests, `IndexChangeLogTests`: 5 tests).
- [x] The related test filters pass: 169 tests in 14 suites (the two new suites, the tree-sitter and LSP workers, the store, the watcher, the reconcile, the metrics, the embedding batch, the 1-based tool surface and the navigation tool).

## Notes
- The first RED run of `IndexChangeLogTests` hung: each test awaited the next event of a live `ChangeLog` stream, and with no change the stream never ends. The test helper now requires that the cursor moved before it reads, thus the change is in the replay buffer.
- With the current `main` of FoundationModelsExtras, the package FoundationModelsCluster adds `Duration.attosecondsPerSecond`. The global `attosecondsPerSecond` of `Examples/IndexBenchmark` then did not compile. It is now `attosecondsInOneSecond`.
