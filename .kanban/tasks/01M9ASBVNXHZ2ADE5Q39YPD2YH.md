---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9b2r4h1gra53mgatzck8s8r
  text: |-
    ### RELEASED to `main` (coordinator, step 3 first half, 2026-12-08). See /tmp/sah-shared/STEP3-first-half.md.
    - Pin Extras to cd1567f or newer.
    - In the catalog test, run `GraphQLCatalogGroupConformance.problems(group:tool:noun:columns:exceptions:operations:hostMakesKey:)` on the `code` group. The old check stays beside it until step 4.
    - `exposure:` is NOT part of this task: it is ^yye7mrt, on a branch. During the move, an operation with no `exposure:` gets a diagnostic, not a failure. If the check fails on it, report that to Extras; do not add exposure here.
    - Send the `main` commit id to swissarmyhammer-f0. Send Extras each part of the type or the check that does not fit.
  timestamp: 2026-12-08T15:00:58.529014+00:00
depends_on:
- 01M9ASBMECZD6TWXQ65QPS3CWC
position_column: todo
position_ordinal: '8980'
title: 'Step 3 (HELD): move the endpoint test to the Extras group check'
---
HELD until the coordinator releases step 3 for this package. Needs the Extras step 1 group check (it replaces the root-field form of `GraphQLCatalogConformance`; Extras `docs/SHARED-SURFACES.md` 035050d, part 5) and the `code` group task and the exposure task of this board. Part of ^qyba2gf.

- [ ] Run the group check on the `code` group in `CodeContextGraphTests`: each field has its type and input, each operation states `exposure:`, the model view equals the `code` tool's `op` choices and description, each GraphQL-only operation is in the generated guidance.
- [ ] Keep the schema golden of the endpoint (part 5: the endpoint goldens stay). #cross-repo #tools