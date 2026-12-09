---
assignees:
- claude-code
depends_on:
- 01M9ASBRWPB0NNE5HZRYYE7MRT
position_column: todo
position_ordinal: '9080'
title: 'Group check on the `code-tool` branch: exposure on each op, CodeTool''s model view, GraphQL-only guidance'
---
Split from ^9ypd2yh (2026-12-09). On `main`, the group check `theGroupAndItsToolConform` runs on the `code` group and `code_search` and passes. These parts can only hold on the `code-tool` branch, or at step 5:

- [ ] Each operation states `exposure:` (^yye7mrt). On `main`, each of the 9 ops of `code_search` gets the diagnostic "does not state exposure" from `diagnostics(group:tool:noun:)`; it becomes a problem at step 4.
- [ ] Run the check against the `code` noun tool (`CodeTool`), not `code_search`, and assert that the model view equals `CodeTool`'s `op` choices and description.
- [ ] Assert that each line of `group.toolGuidance(operations:)` (one per GraphQL-only operation) is in the tool description. Extras' `problems` does not run this at bf71d33 (Extras ^0dsdy3k); take it when Extras gives it.

Build on the `code-tool` branch, after the exposure work. It merges at step 5 with that branch. #cross-repo #tools