---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9ckxr3df146kt42k1yzhvgb
  text: |-
    ### Parked on `main` (board note)
    This card is DONE on branch `code-tool` (882b74e, 7c03445, b971899; reviewed clean; pushed). The branch's own board shows its full history and the clean review. On `main` it is parked in `doing`, so /finish does not redo it. It merges to main at step 5, with Multitool's binding update (the mounted `code_context` names and shapes change). The type `CodeTool` and the branch id were sent to foundationmodelsmultitool-29 and swissarmyhammer-f0.
  timestamp: 2026-12-09T05:20:22.637213+00:00
- actor: claude-code
  id: 01m9cky0yhs83y7wza3v934p57
  text: |-
    ### Keep the branch current (Multitool, 2026-12-08)
    Multitool has noted its step 5 work: mount `CodeTool`, update `resultShapes` for the new names and page shapes, and remove the old tools, in ONE window with our `code-tool` merge. It will say when it is ready. Until then, after each push to `main`, rebase `code-tool` onto `main`, run the gates, and push the branch (force-with-lease on the branch only).
  timestamp: 2026-12-09T05:20:31.697547+00:00
- actor: claude-code
  id: 01m9f0g5qyqgz9mzat15qk2k0z
  text: |-
    ### waiting in review for step 5 (coordinator, 2026-12-09)
    Reviewed clean on branch `code-tool` (c5d58be, rebased on main ef21885, green 1408 unit / 25 integration). Held in `review` on main and on the branch so the board counts do not swing. Step 5 order: ACPAgent and Multitool stop binding the old code tools, then `code-tool` merges (^jj4qjdh). Not for a /finish re-review: nothing changes until then.
  timestamp: 2026-12-10T03:38:38.206041+00:00
- actor: claude-code
  id: 01m9gqcrm6xkg023a7ckhhqpbf
  text: |-
    ### held — waits for the step 5 release (gate ^8a7xmg0)
    - Done and reviewed clean on branch `code-tool` (head 4ab88dd, green on main 19fecfa). The unchecked boxes above are checked on the branch board.
    - Moved out of `review` to `todo`, depends on ^8a7xmg0 (coordinator, 2026-12-10). At the release: merge the branch, then this card closes.
  timestamp: 2026-12-10T19:37:58.150661+00:00
depends_on:
- 01M9BR8Y15KR95MRG1BC33N4D2
- 01M9C2EEGV1R2Q4C0X8FGFB1T1
- 01M9ASC815NC2BN75KW8A7XMG0
position_column: todo
position_ordinal: '8280'
title: 'The `code` noun tool: one OperationTool with search code, search symbols, detect projects'
---
Decision of the coordinator (swissarmyhammer-f0), 2026-12-08. Part of ^qyba2gf. Do it after the stop() hang fix ^c33n4d2.

The user's tool table has a noun tool `code` with three tool operations: `search code`, `search symbols`, `detect projects`. Everything else of code is GraphQL only. Multitool began to build `code`, then stopped: this package already declares those three as `@Operation` types (`search code` and `search symbol` in the internal tool `code_search`, `detect projects` in `code_index`), and a second copy would be wrong. THIS package owns the `code` noun tool.

- [ ] ONE `code` OperationTool (a public type; give its name to Multitool) with exactly those three operations, at tool exposure. Reuse the existing `@Operation` types; do not copy them.
- [ ] The op name is `search symbols` (plural, as in the table). The noun table may keep `symbol` as the singular, with the plural resolved, so `search symbol` stays an alias.
- [ ] Standard pages (`first`/`after`, the shared page shape) and the shared error codes.
- [ ] `operationDescriptor(for:)`, so the host can look an operation up.
- [ ] The short model form. Say what `ModelOperationName` gives for each op. The rule: `code({ op: "search code" })` keeps its noun where the noun is not the tool's noun. Write down the model form of `search symbols` and `detect projects`.
- [ ] NOT mounted now. `CodeContextTools.make` keeps its three hand-written tools until step 5 (^jj4qjdh). Multitool mounts `code` at the mount step, so there is no host break.
- [ ] The other operations (navigation, index, analysis) are GraphQL only. Their `exposure:` is the branch work of ^yye7mrt, not this card.
- [ ] Tests: the tool's `op` choices are exactly the three; each op runs; the descriptor lookup works; the model form is as stated.
- [ ] Send foundationmodelsmultitool-29 and swissarmyhammer-f0 the commit id and the type name to mount. #cross-repo #tools