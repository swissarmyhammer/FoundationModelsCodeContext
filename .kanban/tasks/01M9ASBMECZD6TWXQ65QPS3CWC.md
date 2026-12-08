---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9az8xfpzebxtc45s92ja80y
  text: |-
    ### RELEASED by the coordinator (swissarmyhammer-f0), 2026-12-08 — this task only
    Step 3 is released for THIS task, as an ADDITIVE change, once the code graph cards are on `main` (depends_on). The other step 3 tasks (^yye7mrt, ^9ypd2yh) stay HELD behind gate ^h4h2vmh.
    - Extras origin/main b801a92 has `GraphQLCatalogGroup`, `GraphQLCatalogGroupProviding`, `with(endpoint:)`, the standard `cursor`, `NamePosition.groupField`. Read the pilot: Marketplaces 8c23274.
    - Group name `code`; the `codeContext` endpoint stays the delegate; scope `sessionFolder` (the host maps a session to its endpoint with `with(endpoint:)`).
    - Code is a graph, not a catalog of trashable items. Standard fields (the group states them by omission from `standardFields`): `search` → `searchSymbols` and `cursor` → `cursor` apply. Not applicable: `list` (there is no list of all symbols; `symbols(path:)` takes a path), `show` (`symbol(name:)` is a name lookup that gives a page, not `show(id:)`), `diagnostics` (the standard one is load findings, not LSP diagnostics), and every standard mutation (`add`, `update`, `remove`, `trash`, `restore`, `emptyTrash`). Each graph field is an `extraFields` entry. Feed: `codeChanged` → `changes`.
    - Send the commit id to swissarmyhammer-f0.
  timestamp: 2026-12-08T14:00:14.070326+00:00
- actor: claude-code
  id: 01m9az9m1rvbkfmk97za5tvd8b
  text: |-
    ### Decided by the coordinator (2026-12-08)
    - A non-catalog group states its FORM one time (catalog, or graph/service). Extras chooses the word and the value, and puts it in the group check. WAIT for Extras' id of the form value before setting it; build the rest now.
    - A graph group needs NO standard field and writes no per-field reason: there is NO `standardExceptions` list. (My earlier recommendation is withdrawn.)
    - Confirmed: `search` → `searchSymbols`, `cursor`, the feed `codeChanged`; no list, show, diagnostics, or standard mutation.
    - LSP diagnostics keep a name other than `diagnostics`. `File.diagnostics` is a field of `File`, not a root field, so it does not clash with the standard root `diagnostics`; do not add a root `diagnostics`.
  timestamp: 2026-12-08T14:00:37.176424+00:00
- actor: claude-code
  id: 01m9azabbwq0t0ab7ysmqefnsp
  text: |-
    ### Extras (foundationmodelsextras-4c), design at Extras main 5d50858, part 4, "THE FORM OF A GROUP"
    - A group states its form ONE time: `.catalog` or `.graph`. `code` is `.graph`. The code value `GraphQLCatalogGroup.form` comes with Extras card ^4n9qmey, and Extras will send the id.
    - A `.graph` group needs no standard field. BUT a field that HAS a standard name must have the standard meaning, arguments and result form.
      - Diagnostics: `File.diagnostics` is a field of a node, which Extras names as allowed. There is no root `diagnostics`.
      - `search` → `searchSymbols` must match the standard `search`: `query!`, `first`, `after` → `<Noun>Page { items nextCursor unknownKeys }`. CHECK that `SymbolPage` has `unknownKeys`, or add it in ^hpkkxme. The extra optional `kind` argument must be allowed by the check, or must move into the `query` filter.
      - `cursor` and `codeChanged` apply, because the endpoint has `changes`.
  timestamp: 2026-12-08T14:01:01.052890+00:00
- actor: claude-code
  id: 01m9b2qd6jf5p9qz52b3e0hvsa
  text: |-
    ### Extras id for the form (2026-12-08)
    `GraphQLCatalogGroup.form` landed on Extras main a3b8168; Extras main is now cd1567f. Give the `code` group `form: .graph` with `hasChanges: true`. Run the group check `GraphQLCatalogGroupConformance.problems(...)` (18f6320) on the group in a test. For a `.graph` group it requires no standard field, and it checks that `search` (→ `searchSymbols`) has the standard arguments, including `filter`. Update the Extras pin to a revision that holds cd1567f or later.
  timestamp: 2026-12-08T15:00:34.642054+00:00
- actor: claude-code
  id: 01m9b2r9xcsdgcjn1c6n1eqner
  text: |-
    ### Step 3 first half (coordinator, 2026-12-08). See /tmp/sah-shared/STEP3-first-half.md.
    - The example to follow is Marketplaces 8c23274.
    - A mutation that takes nothing has no argument, so `startLanguageServers` and `stopLanguageServers` take no `input`.
    - A field with a standard name has the standard meaning.
    - Marks from the field view: only if they change nothing for a model today.
    - No `EmptyTrash` rename: this package has no Trash.
    - A requirement that the OLD check adds on the tool side is not built during the hold. Record it as a known issue on ^jj4qjdh.
  timestamp: 2026-12-08T15:01:04.044165+00:00
- actor: claude-code
  id: 01m9be6r4dsf6cmhgptbyjkfqn
  text: |-
    ### Extras 99f06b8
    A `.graph` group can state `countedFilters`. Read the Extras docs for what it means, and state it for the `code` group if `searchSymbols`' `filter` keys (for example `kind`) give exact counts.
  timestamp: 2026-12-08T18:21:11.693337+00:00
depends_on:
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: todo
position_ordinal: '8780'
title: 'Step 3 (HELD): give the `code` group (GraphQLCatalogGroupProviding)'
---
HELD until the coordinator releases step 3 for this package. Needs the Extras step 1 ids: `GraphQLCatalogGroup`, `GraphQLCatalogGroupProviding`, `GraphQLEndpointScope`, `toolGuidance` / `mapLine` (Extras `docs/SHARED-SURFACES.md` 035050d, parts 3, 5, 8, 9). Part of ^qyba2gf. Also needs the code graph tasks of this board, so the group has its fields.

- [ ] Give the group `code` (nouns: symbol, project; owner CodeContext; scope `sessionFolder`) with the static SDL of the `codeContext` endpoint, its non-standard fields (the graph), its feed `changes(after:)` (root `codeChanged(after:)` is made by Multitool), its field marks, and a resolver `(session?) -> any GraphQLEndpoint`.
- [ ] Write the descriptions of `CodeQuery`, `CodeMutation` and the root group fields.
- [ ] Do NOT rename a root field of the endpoint; its resolvers and goldens stay (part 5).
- [ ] This package has no Trash, so the `EmptyTrashInput` → `EmptyTrash<Nouns>Input` rename of step 3 does not apply; say so in the group check exceptions if the check asks. #cross-repo #tools