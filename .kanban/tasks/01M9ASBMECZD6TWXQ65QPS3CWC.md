---
assignees:
- claude-code
depends_on:
- 01M9ASC6WRKFSHSF3QSH4H2VMH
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