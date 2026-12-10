---
assignees:
- claude-code
position_column: todo
position_ordinal: 8b80
title: 'Schema-only form of the `code` group: `CodeContextGraph.schemaOnlyGroup()` (no index, no server, no watcher)'
---
Coordinator (swissarmyhammer-f0, 2026-12-10), /tmp/sah-shared/schema-only-group.md. After step 5 the agent composes its one `sah` schema at start, before a session exists, so each package gives its group in a schema-only form. ADDITIVE: to `main` when green (not a step 5 branch).

Waits for Extras: the generic `SchemaOnlyGraphQLEndpoint(name:version:scope:schema:fieldMarks:nameHints:)` and a compare helper — Extras sends the id.

- [ ] `public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup` for the code group: the SAME schema text, field marks, fields, feeds and name hints as `catalogGroup`; opens no index/store, starts no task, no language server, no watcher, reads no file. Built on Extras' `SchemaOnlyGraphQLEndpoint` (it refuses each call with a coded error; the host binds the real endpoint per call with `GraphQLCatalogGroup.with(endpoint:)`).
- [ ] The schema and the marks today come from a live `CodeContextGraph(context:)` (the SDL from `CodeContextGraphAPI`, the marks from the @Operation types). Make both derivable without a context (the resolver/operating is only needed at a call).
- [ ] Test: `schemaOnlyGroup()` equals `catalogGroup` of a live graph — the schema text, each mark, the hints, fields and feeds (Extras' compare helper); and building it touches no file system / starts nothing (e.g. no temp dir needed; a spy).
- [ ] Full run, review, merge to main; append the main id to /tmp/sah-shared/schema-only-group.md with `>>`; tell foundationmodelsacpagent-76 and the coordinator; rebase `code-tool` and `step5-old-tools` on it. #cross-repo