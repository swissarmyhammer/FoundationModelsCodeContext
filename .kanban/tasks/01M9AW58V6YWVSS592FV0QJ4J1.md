---
assignees:
- claude-code
depends_on:
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: todo
position_ordinal: 8b80
title: 'Skill text: rewrite code-analyzing, code-test and code-map for the code tool and the code graph'
---
Asked by the coordinator (swissarmyhammer-f0), 2026-12-08. Start when the code graph tasks are on this package's `main` (see depends_on). Part of ^qyba2gf.

The repository `skills` (`/Users/wballard/github/swissarmyhammer/skills`) has a draft branch `tool-surface` (0c1f7ac) for the new tool surface. Today `skills/code-analyzing/SKILL.md` is a manual of 21 `tools.code_context.*` functions. Write the new text in THIS repository, not in `skills`; the coordinator copies it to the branch.

- [ ] Write `Documentation/skills/code-analyzing/SKILL.md`, and the calls of its `references/*.md`: the three tool operations of the `code` tool (`search code`, `search symbols`, `detect projects`), and each other thing as a walk of the code graph through `graphql`, group `code`. Example walk: `references { items { symbol { callers { symbol { qualifiedName } } } } }`.
- [ ] Write the new calls for `skills/code-test/SKILL.md` and `skills/code-map/SKILL.md` in the same folder.
- [ ] Each GraphQL document in the text must be one that was RUN against this package's `codeContext` endpoint, with its result checked. Put the documents in a test that runs each one, so the skill text cannot drift from the schema.
- [ ] The documents use the group form of the unified endpoint (`{ code { … } }`). The `codeContext` endpoint is its delegate, so the test runs the inner selection against `codeContext`; say that in the test.
- [ ] Commit, push, and send the commit id to swissarmyhammer-f0. #cross-repo #docs #tools