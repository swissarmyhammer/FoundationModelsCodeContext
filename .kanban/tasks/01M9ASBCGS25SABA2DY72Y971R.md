---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9awd4ybx96ny5r29mw2f65h
  text: |-
    ### User decision (2026-12-08), replaces the trust item of this card
    The "external client" concept goes: one kind of connection, a valid token has full access. Build `startLanguageServers`, `stopLanguageServers` and `rebuildIndex` with NO trust check and no `EXTERNAL_CLIENT_READ_ONLY`. The endpoint already ignores the `viewer` argument (`CodeContextGraph.swift:118`, `:139`, `viewer _:`), so there is no older trust read to remove.
  timestamp: 2026-12-08T13:10:07.051674+00:00
- actor: claude-code
  id: 01m9bmv257drxx86p8qjmt92tt
  text: |-
    ### FolderWatch pin (agentviewkit-0b, 2026-12-08): take it at the start of this task
    FolderWatch main 564c0b9 fixes a start cost: each watcher's start resolved every absent folder of the process on the one serial queue, which made the cost grow as N². Now an absent folder is resolved once, when it is watched; a marker pause only probes; and a burst of watches shares one first pass. There is no API change. Run `swift package update FolderWatch` (root and IntegrationTests) to 564c0b9 or later, in the same commit as this task's code, and confirm the watcher tests stay green.
  timestamp: 2026-12-08T20:17:08.775511+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
position_column: todo
position_ordinal: '8680'
title: 'Code graph: projects, index status, language servers, and the management mutations'
---
Part of ^qyba2gf. Build after the SDL design ^v652405. Additive to the `codeContext` endpoint.

- [ ] Query `projects` → `[Project]` (the field of the tool operation `detect projects`, exposure both).
- [ ] Query `status` → `IndexStatus`.
- [ ] Query `languageServers` → `[LanguageServer]` (was `get lsp_status`).
- [ ] The first `Mutation` type of the endpoint: `startLanguageServers`, `stopLanguageServers`, `rebuildIndex(input: RebuildIndexInput!)` with `RebuildLayer`. GraphQL only. Refuse a viewer with the trust `external` for each mutation, as each catalog endpoint does (`EXTERNAL_CLIENT_READ_ONLY`), using the shared Extras gate if this endpoint already has the viewer trust; otherwise record the gap on this card.
- [ ] Tests through the endpoint; update the schema golden (additive only). #tools