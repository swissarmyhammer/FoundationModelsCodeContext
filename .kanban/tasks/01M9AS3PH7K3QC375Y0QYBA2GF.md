---
assignees:
- claude-code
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
position_column: todo
position_ordinal: '80'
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