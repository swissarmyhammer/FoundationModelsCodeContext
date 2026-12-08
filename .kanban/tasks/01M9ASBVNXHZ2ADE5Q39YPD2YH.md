---
assignees:
- claude-code
depends_on:
- 01M9ASC6WRKFSHSF3QSH4H2VMH
- 01M9ASBMECZD6TWXQ65QPS3CWC
- 01M9ASBRWPB0NNE5HZRYYE7MRT
position_column: todo
position_ordinal: '8980'
title: 'Step 3 (HELD): move the endpoint test to the Extras group check'
---
HELD until the coordinator releases step 3 for this package. Needs the Extras step 1 group check (it replaces the root-field form of `GraphQLCatalogConformance`; Extras `docs/SHARED-SURFACES.md` 035050d, part 5) and the `code` group task and the exposure task of this board. Part of ^qyba2gf.

- [ ] Run the group check on the `code` group in `CodeContextGraphTests`: each field has its type and input, each operation states `exposure:`, the model view equals the `code` tool's `op` choices and description, each GraphQL-only operation is in the generated guidance.
- [ ] Keep the schema golden of the endpoint (part 5: the endpoint goldens stay). #cross-repo #tools