---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9cr5cmdgc2mfmhkb10k1awr
  text: |-
    Research (implement step):
    - skills repo: local `main` (9ea0eb7) holds the source texts; `tool-surface` (0c1f7ac) is only on origin and changes no code-analyzing/code-test/code-map file (gh compare: house-rules, AGENT.md, code-commit, do-task, monitor). Read via local main; the skills repo was not touched (no fetch).
    - Only `references/rust.md` of code-analyzing references holds a tool call (`grepCode` for `#[ignore`). The other 10 reference files have no call, so only rust.md is written here.
    - In the group `code`, the standard search is `search` -> root field `searchSymbols` (CodeContextGraph+Group.swift, Extras SHARED-SURFACES part 4). Every other group field has the root field's name. The test maps a group field to its root field through `catalogGroup.standardFields`/`extraFields`, and keeps the response key with an alias.
    - `Position.callers` calls `operating.inboundCalls` (the live `get inbound_calls`); `Symbol.callers(depth:)` walks the indexed edges. Hover/definition/references answer on a tree-sitter-only fixture (CodeContextGraphNavigationTests).
    - On main the three code-tool ops are `search code`, `search symbol` (code_search; noun alias `symbols`->`symbol`) and `detect projects` (code_index). `limit`/`cursor` of the page exist only on branch `code-tool`.
    - graphql tool: `graphql({ query })`; in runCode `tools.graphql(query, variables, operationName)` gives `data` and throws errors (Multitool UnifiedGraphQLTool.contractText).
  timestamp: 2026-12-09T06:34:27.341591+00:00
- actor: claude-code
  id: 01m9crrmf7wt5f6g3jwekekp04
  text: |-
    ### implement — changed
    - evidence: 8 files. Texts: Documentation/skills/code-analyzing/SKILL.md, Documentation/skills/code-analyzing/references/rust.md, Documentation/skills/code-test/SKILL.md, Documentation/skills/code-map/SKILL.md. Test: Tests/FoundationModelsCodeContextTests/SkillDocumentsTests.swift, plus Support/SkillTexts.swift, Support/GroupDocument.swift, Support/ResponseShape.swift.
    - Documents: 29 fenced ```graphql blocks (code-analyzing 18, rust.md 1, code-test 4, code-map 6), all in the `{ code { … } }` form (one is `mutation { code { rebuildIndex … } }`). The test parses each block out of the Markdown and strips the group wrapper. It maps each group field to its root field through `catalogGroup.standardFields`/`extraFields` (`search` -> `searchSymbols`), keeping the response key with an alias. It runs the result on `codeContext` against a committed fixture with a working-tree change, and checks: no errors, every selected key at every object and list item, and at least one non-null value. RED was seen: with no texts, then with real field errors and an empty `duplicates` walk, which was fixed by adding a near copy to the fixture.
    - Tool calls: 10 (`tools.code.search/searchSymbols/detectProjects` and `code({ op: … })`). Each one is matched to one of the three contract ops through `ModelOperationName.of(verb:noun:toolNoun: "code")`, then run on main's `CodeContextTools` (`search code`, `search symbol` through the noun alias, `detect projects`). The check is that the call gives a result and not a corrective.
    - NOT checked: the `code` noun tool itself (CodeTool is only on branch `code-tool`, and the mount is Multitool's). The page shape of the tool ops (`items`/`nextCursor`, and `cursor` for the next page) is also branch-only, and the text states it only in prose. `tools.graphql(document)` in a snippet is not run. Edges that only a live LSP fills (diagnostics, codeActions, renameEdits, workspaceSymbols, languageServers, implementations, typeDefinition) run with no error and the right keys, but they come back empty on the tree-sitter fixture.
    - Beyond the calls, because of the user's rule "no limit or timeout without a named source": rust.md nextest/`timeout` numbers became placeholders taken from the repo (else ask the user), and so did the code-test `timeout 60`. "After 3 loops" in code-analyzing became "when a loop does not make the area smaller". "10 to 20 types" in code-map became "the types the other sections name". Depth 5 and page 10 cite the schema.
    - Only rust.md of the 11 references has a tool call, so only it is written here.
    - Runs: `swift build --build-tests` exit 0; `swift test` 1352 tests / 116 suites passed; `swift test --package-path IntegrationTests` 23 tests / 16 suites passed; `swift format lint -s -r Sources Tests` clean. The only warning was the allowed mlx-swift_Cmlx "missing creator", once per run.
    - Not done here: the card's "Commit, push, and send the commit id" (the dispatcher said do not commit; that is the commit step). New top-level folder `Documentation/` (docs only, no module), so ARCHITECTURE.md needs no change.
    - next: /review
  timestamp: 2026-12-09T06:44:57.959469+00:00
depends_on:
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: doing
position_ordinal: '8380'
title: 'Skill text: rewrite code-analyzing, code-test and code-map for the code tool and the code graph'
---
Asked by the coordinator (swissarmyhammer-f0), 2026-12-08. Start when the code graph tasks are on this package's `main` (see depends_on). Part of ^qyba2gf.

The repository `skills` (`/Users/wballard/github/swissarmyhammer/skills`) has a draft branch `tool-surface` (0c1f7ac) for the new tool surface. Today `skills/code-analyzing/SKILL.md` is a manual of 21 `tools.code_context.*` functions. Write the new text in THIS repository, not in `skills`; the coordinator copies it to the branch.

- [x] Write `Documentation/skills/code-analyzing/SKILL.md`, and the calls of its `references/*.md` (only `references/rust.md` holds a call): the three tool operations of the `code` tool (`search code`, `search symbols`, `detect projects`), and each other thing as a walk of the code graph through `graphql`, group `code`.
- [x] Write the new calls for `skills/code-test/SKILL.md` and `skills/code-map/SKILL.md` in the same folder.
- [x] Each GraphQL document in the text is RUN against this package's `codeContext` endpoint, with its result checked: `SkillDocumentsTests` reads every fenced `graphql` block (29), and checks no errors, the full shape and a real value.
- [x] The documents use the group form `{ code { … } }`. The test strips the wrapper, runs the inner selection against `codeContext`, and says that the group delegates to it.
- [ ] Commit, push, and send the commit id to swissarmyhammer-f0. #cross-repo #docs #tools