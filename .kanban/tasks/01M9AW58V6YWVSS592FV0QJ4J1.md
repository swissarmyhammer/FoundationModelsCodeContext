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
- actor: claude-code
  id: 01m9cs3pcfe9y1bs687hnfd6f9
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (f9c574c) — 2 findings (2 confirmed, 0 refuted): Tests/FoundationModelsCodeContextTests/Support/GroupDocument.swift:102, Tests/FoundationModelsCodeContextTests/Support/GroupDocument.swift:104 (code-hygiene/disallowed-constructs-swift, no_direct_standard_out_logs). The 4 Documentation/skills/*.md files had no matching validator. Rule code-hygiene/dead-code-swift is not available in the code-hygiene validator (only the generic dead-code rule exists for Swift).
    - next: fix both findings (remove the cause in the whole file), re-test, commit, then re-review.
  timestamp: 2026-12-09T06:51:00.367708+00:00
- actor: claude-code
  id: 01m9cs41g7pd5t15e6zrzksh00
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 8 files (4 skill texts, SkillDocumentsTests and 3 support files)
    - test: green — sah-build-first swift test 1352 passed; IntegrationTests 23 passed; lint clean; build ok
    - commit: f9c574c
    - review: findings — Tests/.../Support/GroupDocument.swift:102, :104 (no_direct_standard_out_logs)
  timestamp: 2026-12-09T06:51:11.751236+00:00
- actor: claude-code
  id: 01m9csn7fk1ket4vmq55s0wmwc
  text: |-
    Fix of the 2 no_direct_standard_out_logs findings (GroupDocument.swift):
    - The two calls were GraphQL's `print(ast:)` (the AST printer, it builds a string; it does not write to standard out). They built text, so they are now no print at all: the endpoint field takes the arguments and the selection as the group document writes them, sliced from the source text.
    - Dead end, for the next agent: slicing by `node.loc.start/end` CRASHES (Range requires lowerBound <= upperBound). GraphQL Swift's parser computes the `loc` of `Argument`, `SelectionSet` and `Field` BEFORE it parses the node's own tokens (`loc:` is the first init argument), so `loc.end` is the end of the token before the node. Only `Name.loc` is right. The fix walks the token list from `field.name.loc.endToken.next` and takes the balanced `( … )` and `{ … }` by token depth (comment tokens skipped), then slices the UTF-8 offsets.
    - `print(ast:)` also reformatted a selection over several lines; the endpoint text now keeps the source text. New unit test `GroupDocumentTests.theEndpointDocumentKeepsTheSourceTextOfTheField` (RED seen: the printer gave a multi-line selection).
    - New `GroupDocumentError` cases: `noLocation`, `unbalanced`.
    - Grep of all files the card added (SkillDocumentsTests, Support/SkillTexts, Support/GroupDocument, Support/ResponseShape, plus the new GroupDocumentTests) for print/debugPrint/dump/_printChanges: none left. No line silenced.
  timestamp: 2026-12-09T07:00:34.931711+00:00
- actor: claude-code
  id: 01m9csn9tx0z7hkwdndmexcfs7
  text: |-
    ### implement — changed
    - evidence: 2 files — Tests/FoundationModelsCodeContextTests/Support/GroupDocument.swift, Tests/FoundationModelsCodeContextTests/GroupDocumentTests.swift (new). `/tmp/sah-build-first swift test` 1353 tests / 117 suites passed; IntegrationTests 23 tests / 16 suites passed; `swift format lint -s -r Sources Tests` clean; `swift build --build-tests` ok. Only warning: the allowed mlx-swift_Cmlx "missing creator", once per run. Both findings checked.
    - next: /review (task left in doing; the "Commit, push, send the commit id" item is the commit step)
  timestamp: 2026-12-09T07:00:37.341593+00:00
- actor: claude-code
  id: 01m9cswcmamf411x9yg6f0tjdj
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (1b38fea) — 0 findings (attempted 7, confirmed 0, refuted 0, failed 0); 2 Swift files reviewed, 4 .kanban files excluded by .reviewignore; both earlier findings (GroupDocument.swift:102, :104) checked. The code-hygiene validator has no `dead-code-swift` rule; its dead-code rules cover only dart, go, python, rust and typescript, plus the generic dead-code rule.
    - next: orchestrator commits, pushes, and sends the commit id to swissarmyhammer-f0 (open subtask)
  timestamp: 2026-12-09T07:04:29.578069+00:00
- actor: claude-code
  id: 01m9csx7evwtjbfmf9xw8jwakc
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 2 test files (fields cut from the source text with no printer; a new test keeps the text as written)
    - test: green — sah-build-first swift test 1353 passed; IntegrationTests 23 passed; lint clean; build ok
    - commit: 1b38fea (on top of f9c574c), pushed 990fbdf..1b38fea
    - review: clean — 0 findings; the id was sent to swissarmyhammer-f0
  timestamp: 2026-12-09T07:04:57.051306+00:00
depends_on:
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: done
position_ordinal: ffa180
title: 'Skill text: rewrite code-analyzing, code-test and code-map for the code tool and the code graph'
---
Asked by the coordinator (swissarmyhammer-f0), 2026-12-08. Start when the code graph tasks are on this package's `main` (see depends_on). Part of ^qyba2gf.

The repository `skills` (`/Users/wballard/github/swissarmyhammer/skills`) has a draft branch `tool-surface` (0c1f7ac) for the new tool surface. Today `skills/code-analyzing/SKILL.md` is a manual of 21 `tools.code_context.*` functions. Write the new text in THIS repository, not in `skills`; the coordinator copies it to the branch.

- [x] Write `Documentation/skills/code-analyzing/SKILL.md`, and the calls of its `references/*.md` (only `references/rust.md` holds a call): the three tool operations of the `code` tool (`search code`, `search symbols`, `detect projects`), and each other thing as a walk of the code graph through `graphql`, group `code`.
- [x] Write the new calls for `skills/code-test/SKILL.md` and `skills/code-map/SKILL.md` in the same folder.
- [x] Each GraphQL document in the text is RUN against this package's `codeContext` endpoint, with its result checked: `SkillDocumentsTests` reads every fenced `graphql` block (29), and checks no errors, the full shape and a real value.
- [x] The documents use the group form `{ code { … } }`. The test strips the wrapper, runs the inner selection against `codeContext`, and says that the group delegates to it.
- [x] Commit, push, and send the commit id to swissarmyhammer-f0: f9c574c, 1b38fea, pushed 990fbdf..1b38fea, sent 2026-12-09. #cross-repo #docs #tools

## Review Findings (2026-12-09 00:49)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 4 file(s) reviewed, 6 not reviewed.

> 2 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 2 file(s)

> 4 file(s) not reviewed — no validator matched:
> - `Documentation/skills/code-analyzing/SKILL.md` — no validator matches this file
> - `Documentation/skills/code-analyzing/references/rust.md` — no validator matches this file
> - `Documentation/skills/code-map/SKILL.md` — no validator matches this file
> - `Documentation/skills/code-test/SKILL.md` — no validator matches this file

- [x] `Tests/FoundationModelsCodeContextTests/Support/GroupDocument.swift:102` `code-hygiene/disallowed-constructs-swift` — no_direct_standard_out_logs: Do not commit print(…), debugPrint(…), dump(…) or _printChanges(), which write to standard out in release. Log to a dedicated logging system, or silence one debug-only line with // swiftlint:disable:next no_direct_standard_out_logs and the reason after it.
- [x] `Tests/FoundationModelsCodeContextTests/Support/GroupDocument.swift:104` `code-hygiene/disallowed-constructs-swift` — no_direct_standard_out_logs: Do not commit print(…), debugPrint(…), dump(…) or _printChanges(), which write to standard out in release. Log to a dedicated logging system, or silence one debug-only line with // swiftlint:disable:next no_direct_standard_out_logs and the reason after it.
