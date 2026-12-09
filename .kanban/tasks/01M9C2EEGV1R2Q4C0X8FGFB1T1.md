---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9c62jr2r2c5zw8wc3ecdvs6
  text: |-
    ### Input from ^72y971r
    The six code_index operations (get status, get lsp_status, stop lsp, start lsp, rebuild index, detect projects) now each have a static `run` that the tool and the GraphQL field both call, so each field maps to one operation (ARCHITECTURE.md records the rule). BUT none of the six declares `facts` today. This card must declare them on the `@Operation`: `change` for start lsp, stop lsp and rebuild index (plus `delete` if rebuild drops rows), and none for the reads. A mark derived from an operation with no facts would otherwise say "no action" for a mutation. Also check the other 19 operations for missing facts.
  timestamp: 2026-12-09T01:18:20.930604+00:00
- actor: claude-code
  id: 01m9c9h7twph6dtqbrd79tpbq7
  text: |-
    ### Extras c66f7ba: a named break, released by the coordinator
    The gate now DENIES a mutation root field that has no operation mark (`UNMARKED_MUTATION`), and the group check reports every query field of a group that has no mark. f0b43fe is the last Extras commit before the break. For a `.graph` group, put a `GraphQLFieldMark(operations: [...])` in `fieldMarks` for EACH root field:
    - a read query may have an empty set, `GraphQLFieldMark()`;
    - a mutation needs the operation of its work.
    If our code_* tools are OperationDescribing, `derivedFieldMarks(toolName:descriptors:)` (fada08f) helps with the declared extra fields. Pin Extras to c66f7ba or later in this card. Add tests that the gate allows each of our mutations, and that the group check reports no unmarked field.
  timestamp: 2026-12-09T02:18:47.004969+00:00
- actor: claude-code
  id: 01m9ce795jkdjptt61tjcjgvef
  text: |-
    ### Research (implement)
    - Extras pinned to bf71d33 (main, after c66f7ba) by `swift package update FoundationModelsExtras` at the root and in IntegrationTests. Package.resolved is gitignored here (branch: main), so the pin lives in the two local resolved files only.
    - No GraphQLCatalogGroup existed in this repo; ACPAgent mounts `CodeContextGraph` directly, so the gate reads `CodeContextGraph.fieldMarks`. `derivedFieldMarks` is a method on a group, so the endpoint gets an internal `.graph` group `code` (standard `search`→searchSymbols, `cursor`, feed `codeChanged`→changes; every other root field as an extra field of the same name), the same pattern as Multitool's FilesGraphGroup.
    - The 25 ops declared neither `facts` nor `isReadOnly`, so OperationDescriptor.facts defaulted to `[.change]` for every op, reads included. Reads get `isReadOnly: true` (facts → `[.read]`, the Kanban pattern), no declared facts.
    - `rebuild index` DOES drop index rows: CodeContext.rebuildIndex → IndexAdmin.rebuildIndex (Store.markAllDirty, UPDATE) → requestIndexPassAndWait → TreeSitterWorker.indexFile: writeChunks runs `DELETE FROM ts_chunks WHERE file_path = ?` for each re-chunked file, and a file gone from disk gets Store.deleteFile (DELETE of its indexed_files row, cascades, recorded in `removed`). So facts `[.change, .delete]`.
    - FLAG for the coordinator: `start lsp` → CodeContext.startLanguageServers → LspSupervisor.start → triggerAutoInstallIfNeeded: with LspAutoInstall enabled (the default) a missing server binary is installed in a background task by `brew`/`npm install -g`/`pipx`/`go install` (Languages/*.swift installers), which reaches the network. The card records start lsp as `change` only (NOT network); I follow that decision, but the code can reach the network on that path.
  timestamp: 2026-12-09T03:40:43.570453+00:00
- actor: claude-code
  id: 01m9ch3snf7xgbz7m4k7dmvfxc
  text: |-
    ### implement — changed
    - Pin: Extras bf71d33 (main, contains c66f7ba), root and IntegrationTests (`swift package update FoundationModelsExtras`; Package.resolved is gitignored). The new Extras broke nothing in this package. The only effect was UNMARKED_MUTATION, which the RED run showed for all three mutations.
    - Facts, one per op, each from the engine code:
      - 22 reads get `isReadOnly: true`, so their facts are `[.read]` and they declare no `facts`. Source: no store write, file write or remove in Ops/, Diagnostics/, Projects/ or Search/. Ops: get/search symbol, list symbol, search code, grep code, find duplicates, query ast, get callgraph, get blastradius, get definition/type_definition/references/implementations/inbound_calls/hover/code_actions/rename_edits ("changes no file")/diagnostics, search workspace_symbol, get status, get lsp_status, detect projects.
      - `start lsp` gets `[.change]`. Source: CodeContext.startLanguageServers → LspSupervisor.start.
      - `stop lsp` gets `[.change]`. Source: CodeContext.stopLanguageServers → supervisor.shutdown.
      - `rebuild index` gets `[.change, .delete]`. Source: Store.markAllDirty (UPDATE), then the pass it waits for: TreeSitterWorker.writeChunks runs DELETE FROM ts_chunks, and Store.deleteFile removes the row of a file that is gone.
    - Marks: a new GraphQL/CodeContextGraph+Group.swift adds the internal `.graph` group `code`. `fieldMarks` = `derivedFieldMarks(toolName:descriptors:operations:)` over code_search, code_navigation and code_index, with the rename map `markOperations`. On top of that, `Query.position` gets `GraphQLFieldMark()`, and `Symbol.source` gets `get symbol`. `cursor` and `Subscription.changes` get the derived empty mark. `rebuildIndex` also lists `get status`, because its resolver runs it.
    - Tests: CodeContextGraphFieldMarksTests has 7 tests, 17 cases. They are: the group check gives [], each Query/Mutation/Subscription root field has a mark, the gate allows each of the three mutations, each mutation has change and neither network nor send, rebuildIndex has delete, 6 content fields have their read op, and no query has an action fact. RED was seen twice: first with no marks, then with marks but no facts.
    - Runs: `swift test` gave 1322 tests in 111 suites, all passed. It ran locally, because sah-build-remote exited 76: another remote run of this folder was busy. IntegrationTests ran locally: 23 tests in 16 suites passed. `swift format lint` was clean, and `swift build --build-tests` built. The only warning was the allowed mlx-swift_Cmlx one. The golden is byte-identical.
    - Departures from the card, each by the dispatch: a read with no operation (`position`) gets the empty mark, not a GraphQL-only operation. No model-tool operation was added.
    - Still open: send the main id to foundationmodelsacpagent-76 and swissarmyhammer-f0 after the commit ("each field of code has a mark"). Also the network flag on `start lsp` auto-install (see the research comment).
    - next: /review
  timestamp: 2026-12-09T04:31:15.119572+00:00
- actor: claude-code
  id: 01m9ch4prjxvams9c4ak2azjn2
  text: |-
    ### Decision: `start lsp` declares `network`
    The implementer found that `start lsp` can reach the network: with auto-install on (the default), it runs brew, `npm install -g`, pipx or `go install` for a missing server binary. A mark must declare what the work can do, so `start lsp` = `[.change, .network]`. The card's earlier "not network" was written before this was known. `stop lsp` = `[.change]`. `rebuild index` = `[.change, .delete]`: it drops and rewrites chunk rows, and `Store.deleteFile` removes a file that is gone. The 22 reads are `isReadOnly`. Effect: the rule judge may run on `startLanguageServers`, a rare admin mutation; that is correct under the user's rule that a person's mutation gets the same checks as a model's.
  timestamp: 2026-12-09T04:31:44.914474+00:00
- actor: claude-code
  id: 01m9chca3mh0jmr03qcpkgqz59
  text: |-
    ### implement — changed (coordinator correction: start lsp network)
    - `start lsp` now declares `facts: [.change, .network]`, with a source comment: the auto-install of a missing server runs a package manager (brew, npm, pipx, go install). `stop lsp` stays `[.change]`, and `rebuild index` stays `[.change, .delete]`.
    - Tests: `theLocalMutationMarkChangesAndUsesNoNetwork` covers rebuildIndex and stopLanguageServers (change, and no network or send). The new `theStartMarkChangesAndUsesTheNetwork` checks that startLanguageServers has change and network and no send. RED: only the start test failed, then GREEN: 8 tests, 1 suite.
    - Full unit suite ran through /tmp/sah-build-first, as the coordinator said: 1323 tests in 111 suites passed. Lint was clean, and `/tmp/sah-build swift build --build-tests` built. The only warning was the allowed mlx-swift_Cmlx one.
    - About the earlier remote 76: my first filtered remote run was waiting in the m3u1 queue all along (the coordinator stopped it). The 76 was that run holding the folder's busy mark, not a fault.
    - Subtasks 1–5 are ticked. "Send the main id" stays open: it needs the commit. Nothing is committed.
    - next: /review
  timestamp: 2026-12-09T04:35:54.100174+00:00
- actor: claude-code
  id: 01m9chpn0f5vtc2f17j51vr3vq
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (6c9927f) — 0 findings (attempted 7, failed 0, skipped 0); 28 files reviewed, 4 .kanban/ files excluded by .reviewignore. No prior Review Findings sections. Rule code-hygiene/dead-code-swift is not available (code-hygiene has dead-code-{dart,go,python,rust,typescript} and dead-code.md only).
    - next: orchestrator pushes and sends the main id to foundationmodelsacpagent-76 and swissarmyhammer-f0 (the one open subtask, not a code finding).
  timestamp: 2026-12-09T04:41:32.943704+00:00
- actor: claude-code
  id: 01m9chq8eac2amav7dcn6vgt32
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — 28 files (internal `.graph` group `code` with derivedFieldMarks; facts on all 25 operations; CodeContextGraphFieldMarksTests)
    - test: green — sah-build-first swift test 1323 passed; IntegrationTests 23 passed; lint clean; build ok
    - commit: 6c9927f; pushed with ^72y971r (b7a3e58, 7a35854) as e412ebf..6c9927f
    - review: clean — 0 findings
    - the id was sent to foundationmodelsacpagent-76 and swissarmyhammer-f0: "each field of code has a mark"
  timestamp: 2026-12-09T04:41:52.842281+00:00
depends_on:
- 01M9ASBCGS25SABA2DY72Y971R
position_column: done
position_ordinal: ff9d80
title: 'Field marks: every root field of the codeContext endpoint carries its declared operation facts'
---
PRIORITY (coordinator, 2026-12-08). ACPAgent's lane K, the `graphql` mount, cannot merge without it. Do it right after ^72y971r, which adds the endpoint's first mutations.

The fact: since Rules 520c262, the gate sends every mutation field that has NO operation mark to the rule check with EVERY action fact (change, delete, network, send, delegate). The builtin rule `secrets-out` then becomes a candidate and the judge model runs: a person's edit waits 3–7 s, and is refused when the judge model is not loaded. The fix is that each field carries its DECLARED facts. Today the endpoint has NO field marks at all (`git grep fieldMarks Sources` is empty). On main e412ebf it has no mutation either, so nothing waits for the judge today. ^72y971r adds `startLanguageServers`, `stopLanguageServers` and `rebuildIndex`.

- [x] Return `GraphQLCatalogGroup.derivedFieldMarks(tool:operations:)` (Extras 1fa4cfb or newer; the feed mark is in 4f4165f; we pin d3aa6fd or later) from the endpoint's `fieldMarks`. Leave NO root field, NO feed (`changes`) and NO field that gives content without a mark. (Done with `derivedFieldMarks(toolName:descriptors:operations:)` over the three tools, the internal `.graph` group `code`, Extras bf71d33.)
- [x] Rename map where a field's operation has another name: `searchSymbols` → `search symbol`, `searchCode` → `search code`, `projects` → `detect projects`, `languageServers` → `get lsp_status`, `status` → `get status`, `grep` → `grep code`, `duplicates` → `find duplicates`, `queryAst` → `query ast`, `blastRadius` → `get blastradius`, `workspaceSymbols` → `search workspace_symbol`, `symbol` → `get symbol`, `symbols`/`file` → `list symbol`, `hover` → `get hover`, `definition` → `get definition`, `position` → the read of the navigation ops, `startLanguageServers` → `start lsp`, `stopLanguageServers` → `stop lsp`, `rebuildIndex` → `rebuild index`. Check each against the real op strings.
- [x] For a field that has no tool operation (for example `cursor`, `changes`, `position`), declare a GraphQL-only operation with its true facts (a read). (By the dispatch: a read with no operation gets the empty mark `GraphQLFieldMark()`; no new operation.)
- [x] Facts: the reads have no action fact. `startLanguageServers` and `stopLanguageServers` have `change` (they start or stop local processes; NOT `network` or `send`). `rebuildIndex` has `change` and `delete` if it drops index rows. Take each from the operation's declared `facts`. (Coordinator correction: `start lsp` is `[.change, .network]`, because auto-install runs a package manager; `stop lsp` `[.change]`; `rebuild index` `[.change, .delete]`; the reads are `isReadOnly`.)
- [x] Tests: the group check reports no unmarked field. A mutation has `change` and no `network` or `send`. A field that gives content has its read operation. (`startLanguageServers` has `change` and `network`, and no `send`.)
- [ ] Send the `main` id to foundationmodelsacpagent-76 and swissarmyhammer-f0, with one line: "each field of code has a mark", or the list of fields that cannot have one yet and why. #cross-repo #tools