---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9e0wjgk9k3p42xz4ahmdnwb
  text: |-
    ### parked on main — done on branch code-tool
    - The work and the clean review are on branch `code-tool` f094776 (card in `done` there). Parked in `doing` on main so /finish does not pick it up again; it reaches `done` on main when `code-tool` merges at step 5 (^jj4qjdh), like ^w0vzrv0.
  timestamp: 2026-12-09T18:26:10.067955+00:00
- actor: claude-code
  id: 01m9f0g6qg2d3yvscx7ra557fh
  text: |-
    ### waiting in review for step 5 (coordinator, 2026-12-09)
    Reviewed clean on branch `code-tool`; merges with it at step 5 (^jj4qjdh). Held in `review` on main and on the branch so the board counts do not swing.
  timestamp: 2026-12-10T03:38:39.216091+00:00
depends_on:
- 01M9ASBRWPB0NNE5HZRYYE7MRT
position_column: review
position_ordinal: '8180'
title: 'Group check on the `code-tool` branch: exposure on each op, CodeTool''s model view, GraphQL-only guidance'
---
Split from ^9ypd2yh (2026-12-09). On `main`, the group check `theGroupAndItsToolConform` runs on the `code` group and `code_search` and passes. These parts can only hold on the `code-tool` branch, or at step 5:

- [ ] Each operation states `exposure:` (^yye7mrt). On `main`, each of the 9 ops of `code_search` gets the diagnostic "does not state exposure" from `diagnostics(group:tool:noun:)`; it becomes a problem at step 4.
- [ ] Run the check against the `code` noun tool (`CodeTool`), not `code_search`, and assert that the model view equals `CodeTool`'s `op` choices and description.
- [ ] Assert that each line of `group.toolGuidance(operations:)` (one per GraphQL-only operation) is in the tool description. Extras' `problems` does not run this at bf71d33 (Extras ^0dsdy3k); take it when Extras gives it.

Build on the `code-tool` branch, after the exposure work. It merges at step 5 with that branch. #cross-repo #tools