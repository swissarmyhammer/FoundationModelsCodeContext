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
depends_on:
- 01M9ASBCGS25SABA2DY72Y971R
position_column: todo
position_ordinal: '8e80'
title: 'Field marks: every root field of the codeContext endpoint carries its declared operation facts'
---
PRIORITY (coordinator, 2026-12-08). ACPAgent's lane K, the `graphql` mount, cannot merge without it. Do it right after ^72y971r, which adds the endpoint's first mutations.

The fact: since Rules 520c262, the gate sends every mutation field that has NO operation mark to the rule check with EVERY action fact (change, delete, network, send, delegate). The builtin rule `secrets-out` then becomes a candidate and the judge model runs: a person's edit waits 3–7 s, and is refused when the judge model is not loaded. The fix is that each field carries its DECLARED facts. Today the endpoint has NO field marks at all (`git grep fieldMarks Sources` is empty). On main e412ebf it has no mutation either, so nothing waits for the judge today. ^72y971r adds `startLanguageServers`, `stopLanguageServers` and `rebuildIndex`.

- [ ] Return `GraphQLCatalogGroup.derivedFieldMarks(tool:operations:)` (Extras 1fa4cfb or newer; the feed mark is in 4f4165f; we pin d3aa6fd or later) from the endpoint's `fieldMarks`. Leave NO root field, NO feed (`changes`) and NO field that gives content without a mark.
- [ ] Rename map where a field's operation has another name: `searchSymbols` → `search symbol`, `searchCode` → `search code`, `projects` → `detect projects`, `languageServers` → `get lsp_status`, `status` → `get status`, `grep` → `grep code`, `duplicates` → `find duplicates`, `queryAst` → `query ast`, `blastRadius` → `get blastradius`, `workspaceSymbols` → `search workspace_symbol`, `symbol` → `get symbol`, `symbols`/`file` → `list symbol`, `hover` → `get hover`, `definition` → `get definition`, `position` → the read of the navigation ops, `startLanguageServers` → `start lsp`, `stopLanguageServers` → `stop lsp`, `rebuildIndex` → `rebuild index`. Check each against the real op strings.
- [ ] For a field that has no tool operation (for example `cursor`, `changes`, `position`), declare a GraphQL-only operation with its true facts (a read).
- [ ] Facts: the reads have no action fact. `startLanguageServers` and `stopLanguageServers` have `change` (they start or stop local processes; NOT `network` or `send`). `rebuildIndex` has `change` and `delete` if it drops index rows. Take each from the operation's declared `facts`.
- [ ] Tests: the group check reports no unmarked field. A mutation has `change` and no `network` or `send`. A field that gives content has its read operation.
- [ ] Send the `main` id to foundationmodelsacpagent-76 and swissarmyhammer-f0, with one line: "each field of code has a mark", or the list of fields that cannot have one yet and why. #cross-repo #tools