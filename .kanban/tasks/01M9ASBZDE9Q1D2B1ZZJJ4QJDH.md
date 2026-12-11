---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9ftt39mgqefpjbnf9dnzwht
  text: |-
    Picked up on branch `step5-old-tools` (from `code-tool` 84616e3), per NOTES note 50: branch work now, merge at the release.

    Research:
    - `CodeContextTools.make` gives `code_search` (wrapped in `CodeContextGroupTool`, which gives the group `code`), `code_navigation`, `code_index`. `CodeTool` (public, `make(context:)` returns a bare `OperationDescribing`) is the `code` noun tool with `search code`, `search symbols`, `detect projects`; it is not mounted by `make` today.
    - Field marks: `CodeContextGraph.markTools(operating:)` fuses the three tools only to read their field views; `marks(of:tools:)` derives each mark with `GraphQLFieldOperation(tool: <tool name>, ...)`. So each mark today names the tool `code_search` / `code_navigation` / `code_index` as the tool of its operation. Extras gives the designed path for a package with operation types and no tool: `OperationDescriptor.descriptors(of:)` / `OperationDescriptor.init(_:resolver:)` ("an endpoint that derives its field marks"), and `derivedFieldMarks(toolName:descriptors:...)`.
    - The mark's `tool` name is read in Extras only by `GraphQLOperationFieldConformance` (operation.tool == tool); no reader in Multitool main.
    - Skill texts under Documentation/skills already name only the `code` tool and GraphQL fields (step 3 work); nothing there names the old tools.
    - IntegrationTests name none of the old tools.
    - Consumers on origin/main: ACPAgent b1f2493c `Tools/ToolCatalog.swift` (`addGroup(named: codeContextGroupName /* "code_context" */, try CodeContextTools.make(context:))`); Multitool a7a795e6 `MultiTool+ForgivingBindings.swift` and `Discovery/VerbSynonyms.swift` (`code_context.<verb>` paths).

    Choice (smallest public change): KEEP `CodeContextTools.make(context:includesSchemaInInstructions:)` with the same signature; it now gives one tool, the `code` noun tool (CodeTool's fused tool) wrapped in `CodeContextGroupTool`, so a host still finds the group `code` on it. `toolNames` becomes `["code"]`, `operationNames` `["code": [search code, search symbols, detect projects]]`. ACPAgent's `ToolCatalog` compiles unchanged.
  timestamp: 2026-12-10T11:18:26.356016+00:00
- actor: claude-code
  id: 01m9fxh5ymbptbhaammtcfbnqa
  text: |-
    ## Mapping for consumers: old op of `code_search` / `code_navigation` / `code_index` → new form

    `CodeContextTools.make(context:includesSchemaInInstructions:)` keeps its signature and now gives ONE tool, `code` (CodeTool's fused tool, which still gives the group `code`). A Multitool group mount (`addGroup(named:)`) of it gives the snippet verbs `search`, `searchSymbols`, `detectProjects`. Everything else is a field of the GraphQL group `code` (`query { code { ... } }`, `mutation { code { ... } }`; field names from Tests/.../Goldens/codeContext.graphql; lines and columns 1-based; lists paged with `first`/`after`).

    | Old tool | Old op (snippet) | New form |
    |---|---|---|
    | code_search | `search code` (searchCode) | `code` tool op `search` (declared `search code`, snippet `search`); GraphQL `code { searchCode(query:) }` |
    | code_search | `search symbols` / `search symbol` (searchSymbols / searchSymbol) | `code` tool op `search symbols` (snippet `searchSymbols`; `search symbol` still resolves); GraphQL `code { search(query:, filter:) }` (root `searchSymbols`) |
    | code_index | `detect projects` (detectProjects) | `code` tool op `detect projects` (snippet `detectProjects`); GraphQL `code { projects }` |
    | code_search | `get symbol` (getSymbol) | `code { symbol(name:) { items { name kind file { path } startLine endLine source } } }` |
    | code_search | `list symbol` (listSymbol) | `code { symbols(path:) { ... } }` or `code { file(path:) { symbols { ... } } }` |
    | code_search | `get callgraph` (getCallgraph) | `code { symbol(name:) { items { callers(depth:) { ... } } } }` (inbound) / `callees(depth:)` (outbound) |
    | code_search | `get blastradius` (getBlastradius) | `code { blastRadius(paths:, symbol:, scope:, maxHops:) { ... } }` |
    | code_search | `grep code` (grepCode) | `code { grep(pattern:, languages:, glob:) { items { ... } } }` |
    | code_search | `find duplicates` (findDuplicates) | `code { duplicates(path:, minSimilarity:) { items { ... } } }` |
    | code_search | `query ast` (queryAst) | `code { queryAst(language:, query:, path:) { items { ... } } }` |
    | code_navigation | `get definition` (getDefinition) | `code { position(path:, line:, column:) { definition { ... } } }` or `code { definition(path:, line:, column:) }` |
    | code_navigation | `get type_definition` (getTypeDefinition) | `code { position(path:, line:, column:) { typeDefinition { ... } } }` |
    | code_navigation | `get hover` (getHover) | `code { position(path:, line:, column:) { hover { text } } }` or `code { hover(path:, line:, column:) { text } }` |
    | code_navigation | `get references` (getReferences) | `code { position(...) { references(includeDeclaration:) { items { ... } } } }` |
    | code_navigation | `get implementations` (getImplementations) | `code { position(...) { implementations { items { ... } } } }` |
    | code_navigation | `get code_actions` (getCodeActions) | `code { position(path:, line: startLine, column: startCharacter) { codeActions(endLine:, endColumn:) { ... } } }` |
    | code_navigation | `get rename_edits` (getRenameEdits) | `code { position(...) { renameEdits(newName:) { ... } } }` |
    | code_navigation | `get inbound_calls` (getInboundCalls) | `code { position(...) { callers { ... } } }` |
    | code_navigation | `search workspace_symbol` (searchWorkspaceSymbol) | `code { workspaceSymbols(query:) { items { ... } } }` |
    | code_navigation | `get diagnostics` (getDiagnostics) | `code { file(path:) { diagnostics { ... } } }` (per file; the old `scope: working/sha` has no field) |
    | code_index | `get status` (getStatus) | `code { status { ... } }` |
    | code_index | `get lsp_status` (getLspStatus) | `code { languageServers { command state ... } }` |
    | code_index | `stop lsp` (stopLsp) | `mutation { code { stopLanguageServers { ... } } }` |
    | code_index | `start lsp` (startLsp) | `mutation { code { startLanguageServers { ... } } }` |
    | code_index | `rebuild index` (rebuildIndex) | `mutation { code { rebuildIndex(input: { layer: TREE_SITTER|LSP|EMBEDDING|ALL }) { ... } } }` |

    The same table is in docs/tools.md ("The fields of the group `code`").

    ## Lines that must change in consumers (read-only from origin/main)

    FoundationModelsACPAgent origin/main b1f2493c:
    - Sources/FoundationModelsACPAgent/Tools/ToolCatalog.swift:1157-1158 `builder.addGroup(named: codeContextGroupName, try CodeContextTools.make(context: lease.context))`: compiles unchanged; it now mounts the one `code` tool. Decide the group name: `codeContextGroupName = "code_context"` (:329) → `"code"` (the noun), or mount with `withOperationTool(noun: CodeTool.name, tool: try CodeTool.make(context:))` and keep the group from `CodeContextGraph` (already built at :621-622).
    - ToolCatalog.swift:325-328 (doc: "three fused tools", `tools.code_context.getSymbol`), :94, :620, :794 ("its three tools as the verbs of the `tools.code_context` group"), :1110, :1137, :1351: docs naming `tools.code_context` verbs.
    - ToolCatalog.swift:331-343 `codeContextTemplateGroup = "codeContext"` and `templateGroupSurfaceNames`, :714, :1446: the template key / surface name of the group, if the group is renamed.
    - Sources/FoundationModelsACPAgent/Tools/SessionAgentTools.swift:59 (doc example `code_context`).
    - Package.swift:194 and README.md:400 (`tools.code_context.*` verbs).
    - Tests/FoundationModelsACPAgentTests/ToolCatalogTests.swift:423-433 (`CodeContextTools.make` "three fused tools" verb list), Integration/SkillsLibraryTests.swift:213 (`tools.code_context.getCallgraph`), SessionAgentToolsTests.swift:338,552,561,784,864, SkillOutputProtectionTests.swift:20, Tests/Fixtures/skills/fixture-explore/SKILL.md:19-23 (`tools.code_context.listSymbol/getSymbol/getCallgraph`) and Tests/Fixtures/skills/README.md:14.

    FoundationModelsMultitool origin/main a7a795e6:
    - Sources/FoundationModelsMultitool/MultiTool+ForgivingBindings.swift:121-132 (the list-key table: `code_context.grepCode/searchCode/searchSymbol/getReferences/getImplementations/getInboundCalls/getDefinition/getTypeDefinition/listSymbol/getSymbol`) and :198-207 (the `code_context.*` verb set, incl. `getHover/getCallgraph/getBlastradius`), :335 (`path === "code_context.grepCode"`), docs :56, :60, :85, :88, :109-110.
    - Sources/FoundationModelsMultitool/Discovery/VerbSynonyms.swift:57, :65-91 (`codeContextRows`: `code_context.searchSymbol/getDefinition/getReferences/getInboundCalls/listSymbol/grepCode/getCallgraph/getBlastradius`), :149.
    - Sources/FoundationModelsMultitool/Invocation/ToolInvoker.swift:604 (doc), Discovery/UnknownToolHint.swift:458 (comment).
    - Tests naming `code_context`: CodeContextListResultTests, CodeContextSynonymTests, EmptyListResultTests, EnumValueSynonymTests, GroupAliasBindingTests, InnerCallWitnessOpTests, NoTurn24ForgivingTests, SharedVerbAliasTests, SnippetErrorLineTests, SnippetRepairTests, SymbolResultReadAsItemTests, SymbolResultShapeTests, VerbAliasHintTests.
    Only `search`/`searchSymbols`/`detectProjects` stay snippet verbs; every other `code_context.<verb>` row has no verb to name after step 5 (its target is a GraphQL field).

    ## For the coordinator: the tool name in the marks
    Each field mark keeps the tool name of its operation as before (`code_search` / `code_navigation` / `code_index`), as asked ("marks unchanged"), held in `CodeContextGraph.markOperationSets`. Those names no longer name a tool. If the marks should name `code` instead, it is a change of the three `tool:` strings of that table and of `expectedMarkOperations` in CodeContextGraphFieldMarksTests.
  timestamp: 2026-12-10T12:05:59.892567+00:00
- actor: claude-code
  id: 01m9fxx6dwn679h2nrkwhnftxm
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build swift test` → 1415 tests in 125 suites passed, exit 0, one warning line = the allowed mlx "missing creator" line; `swift build` exit 0, `swift build --build-tests --package-path IntegrationTests` exit 0, no other warning. RED seen first: the new CodeContextToolsTests failed (6 issues) on the old factory; the marks test (`theMarksAreTheMarksOfTheThreeToolsBefore`, the full set dumped from the code before the change) passed before and after the refactor. The one rerun of the full suite followed a compile fix (SearchOperationsTests still called CodeSearchTool), not a flake check.
    - files: deleted Tools/Search/CodeSearchTool.swift, Tools/Navigation/CodeNavigationTool.swift, Tools/Index/CodeIndexTool.swift; CodeContextTools.swift (make gives the one `code` tool with the group; toolNames ["code"]); CodeContextGraph+Group.swift (`MarkOperationSet`, `markOperationSets`, `marks(of:operationSets:)` replace `markTools`/`marks(of:tools:)`, descriptors from `OperationDescriptor.descriptors(of:)`); CodeContextGraph.swift; CodeTool.swift, CodeContextDefaults.swift, ToolScopeKind.swift, ToolSupport.swift and the 25 operation files (doc lines only); tests: CodeContextToolsTests (rewritten), CodeContextGraphFieldMarksTests (+marks golden), Search/Navigation/IndexOperationsTests (renamed from Code*ToolTests, run through `ToolTest.fusing(markSet:)`, removed tests of the removed tools' names and alias tables), ToolTestSupport, CodeContextGraphGroupTests, CodeContextToolsPublicAPITests, ToolsDocumentationTests (+ each operation named in docs/tools.md), InferredPositionTests, OneBasedToolSurfaceTests, GitTestSupport; docs: README.md, ARCHITECTURE.md, docs/tools.md (rewritten, with the field table), plan.md, Examples/CodeContextExample/main.swift. Documentation/skills and IntegrationTests named no old tool: unchanged.
    - note: the `git rm`/`git mv` left the deletions and renames staged in the index; nothing is committed.
    - next: /test then /review; merge only at the step 5 release (^8a7xmg0). Coordinator question: the marks keep the tool names code_search/code_navigation/code_index (see the comment above).
  timestamp: 2026-12-10T12:12:33.596876+00:00
- actor: claude-code
  id: 01m9fy4c11yxz12w3y6r405z6j
  text: |-
    ## Mapping addendum: the tool name of each field mark (coordinator decision, 2026-12-10)

    The marks must name a tool that exists. Each field mark of the `codeContext` endpoint / group `code` now names the tool `code` (`CodeTool.name`, the one tool of `CodeContextTools.make`) for each of its operations. Before: `code_search` (search ops), `code_navigation` (navigation ops), `code_index` (index ops).

    - Unchanged: each marked coordinate, the operations (op strings) of each mark, their facts, `isReadOnly`, and the `personOnly`/`parentOnly` of each mutation; the group check reports no problem.
    - Changed: `GraphQLFieldOperation.tool` = `code` for every mark, e.g. `Query.hover` → `code: get hover` (was `code_navigation: get hover`), `Mutation.rebuildIndex` → `code: rebuild index`, `code: get status` (was `code_index: ...`), `Query.searchSymbols` → `code: search symbols` (was `code_search: ...`).
    - For a consumer: a rule or check that keys on the tool name of a mark must use `code`, not `code_search` / `code_navigation` / `code_index`.

    Code: the three `tool:` strings in `CodeContextGraph.markOperationSets` are `CodeTool.name`. The test `eachMarkHasTheOperationsOfItsFieldOfTheCodeTool` (renamed from `theMarksAreTheMarksOfTheThreeToolsBefore`) pins every marked field with the same operations, each of tool `code`. `git grep code_search|code_navigation|code_index` in Sources and Tests finds nothing (ARCHITECTURE.md keeps one historical sentence that the three tools went at step 5). Test helper `ToolTest.fusing(markSet:)` now finds a set by an operation it holds.
  timestamp: 2026-12-10T12:16:28.705576+00:00
- actor: claude-code
  id: 01m9fy9nh2djqa86cfzwh23kab
  text: |-
    ### implement — changed
    - evidence: the field marks now name the tool `code` (coordinator decision). `/tmp/sah-build swift test --filter 'FieldMarks|CodeContextGraph|CodeContextTools'` → 197 tests in 11 suites passed; full `/tmp/sah-build swift test` → 1415 tests in 125 suites passed, exit 0, only the allowed mlx warning; `swift format lint -s -r Sources Tests` first found one problem, SearchOperationsTests.swift:646 `[TrailingComma] remove trailing comma from the last element in single line collection literal` (a one-element literal left after a tool-alias row was removed). Fixed with `swift format -i` on that file; lint then exits 0, and `--filter SearchOperationsTests` → 21 tests passed. `git grep code_search|code_navigation|code_index` → nothing in Sources or Tests.
    - files: Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift (`tool: CodeTool.name` ×3, doc), ARCHITECTURE.md, Tests/.../CodeContextGraphFieldMarksTests.swift (expected table uses tool `code`; test renamed to `eachMarkHasTheOperationsOfItsFieldOfTheCodeTool`), Tests/.../ToolTestSupport.swift (`fusing(markSet:)` finds a set by an operation it holds), Search/Navigation/IndexOperationsTests.swift (doc lines; Search also the trailing comma).
    - next: /test, then /review; merge only at the step 5 release (^8a7xmg0).
  timestamp: 2026-12-10T12:19:22.274359+00:00
- actor: claude-code
  id: 01m9fyqs22z0jhsny6dy35n8p4
  text: |-
    ### test — green
    - evidence: `/tmp/sah-build swift test` exit 0, 1415 tests in 125 suites passed, 0 failed, 0 skipped; `swift test --package-path IntegrationTests` (venv on PATH) exit 0, 25 tests in 18 suites passed, 0 failed, 0 skipped; `swift build` (with the Examples targets) exit 0; `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift` exit 0 with no output. The only warning in each build is the CLAUDE.md mlx-swift_Cmlx.bundle "missing creator" warning. Run on uncommitted step5-old-tools (Extras 2ba803a, FolderWatch 7239247, mlx-swift 6ba624b), no SWIFT_BACKTRACE, no fixes needed.
    - next: review
  timestamp: 2026-12-10T12:27:04.642945+00:00
- actor: claude-code
  id: 01m9fyzsakezpcd7az6gkzfmwe
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (746437f) — 51 files reviewed, counts findings 0 / confirmed 0 / refuted 0 (14 attempted, 0 failed). Not covered by a validator: ARCHITECTURE.md, README.md, docs/tools.md, plan.md; tool-rule declines were only for the 6 deleted files. Driver checks: all 25 @Operation types are in `CodeContextGraph.markOperationSets` (3 also in `CodeTool`: search code, search symbols, detect projects); `CodeContextGraphFieldMarksTests.eachMarkHasTheOperationsOfItsFieldOfTheCodeTool` pins every field's operations with tool `code`; no reference to CodeSearchTool/CodeNavigationTool/CodeIndexTool/markTools or the old tool names remains in Sources, Tests, Examples, README.md or docs/tools.md (ARCHITECTURE.md names them only as removed at step 5).
    - next: merge waits for the step 5 release (^8a7xmg0); sending the consumer mapping is the coordinator's step.
  timestamp: 2026-12-10T12:31:27.059333+00:00
- actor: claude-code
  id: 01m9fz06gptp941yz18xwhy7xz
  text: |-
    ### finish iteration 1 — clean; waiting in review for the step 5 release
    - implement: changed — the three old tools removed; CodeContextTools.make gives the `code` tool; marks from the operations, tool `code`
    - test: green — swift test 1415/125; IntegrationTests 25/18, 0 skipped; build; lint
    - commit: 746437f (branch step5-old-tools, pushed)
    - review: clean — 0 findings
    - Held in `review` (not done): it merges only at the step 5 release (^8a7xmg0), after ACPAgent and Multitool stop binding the old tools. Mapping sent to ACPAgent, Multitool, testudoapp-a4 and the coordinator.
  timestamp: 2026-12-10T12:31:40.566153+00:00
- actor: claude-code
  id: 01m9g7qkx11ztwfcay0aeepvc0
  text: |-
    Rebased the step-5 branches onto main 93203fa (^wsvr4z2 schemaOnlyGroup). Not pushed.
    - code-tool: was 1a4f5b1, now f1f9eab. No conflicts.
    - step5-old-tools: `rebase --onto code-tool 1a4f5b1`, now bcff9fa. Conflicts were all in 8c331c6 (now 0b6525f). Resolved inside that commit:
      - CodeContextGraph+Group.swift: kept the branch's `markOperationSets` / `MarkOperationSet` / `marks(of:operationSets:)` (tool `code`). Kept main's context-free `derivedFieldMarks()`, which now reads `markOperationSets`. Removed `markTools` and `marks(of:tools:)`. Live init and `schemaParts()` both call `derivedFieldMarks()`, so there is ONE path to the marks.
      - CodeContextGraph.swift init: `fieldMarks = Self.derivedFieldMarks()` (main's side).
      - Removed Tools/CodeContextToolDefinition.swift. Nothing needs it once the three tools are gone.
      - CodeContextGraphSchemaPartsTests: `theMarksAreTheMarksOfTheTools` built the removed tools. It is replaced by `theMarksAreTheMarksOfTheOperationSetsOverALiveGroup`: parts.fieldMarks == marks(of: liveGraph.group(marks: .none), operationSets: markOperationSets). Dropped the unused `import Operations`. The GraphQLSchemaOnlyGroupCheck and STORE_NOT_BOUND tests are unchanged, and so is the branch's every-mark-names-`code` test.
      - ARCHITECTURE.md: took the branch paragraph and added derivedFieldMarks() as the one context-free path. The schemaParts bullet now says the marks come from the operation sets.
      - The .kanban files merged with no conflict.
    - On step5-old-tools: `/tmp/sah-build swift test` passed 1424 tests / 126 suites, 0 failed, 0 skipped. `swift test --package-path IntegrationTests` (venv PATH) passed 25 tests / 18 suites, 0 skipped. `swift build` passed. `swift format lint` exited 0. The only warning was the allowed mlx "missing creator".
  timestamp: 2026-12-10T15:04:16.545542+00:00
- actor: claude-code
  id: 01m9g7qnzsmga52n813yx0c2gn
  text: |-
    ### implement — changed
    - evidence: step5-old-tools bcff9fa (0b6525f holds the resolution): Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift, Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift, Sources/FoundationModelsCodeContext/Tools/CodeContextToolDefinition.swift (deleted), Tests/FoundationModelsCodeContextTests/CodeContextGraphSchemaPartsTests.swift, ARCHITECTURE.md. code-tool is f1f9eab (no conflict). Unit tests 1424 passed, integration 25 passed, 0 skips. Build and lint clean.
    - next: the coordinator releases step 5. Push the branches when step 5 merges.
  timestamp: 2026-12-10T15:04:18.681410+00:00
- actor: claude-code
  id: 01m9g7xnxrxcyncc5ypng6zkng
  text: |-
    ### review — clean
    - evidence: `review sha 0b6525f~1..0b6525f` run on step5-old-tools (head bcff9fa): counts findings 0, confirmed 0, refuted 0 (14 validators attempted, 0 failed). 52 files reviewed. 6 files not reviewed: 2 `.kanban/` by .reviewignore, and ARCHITECTURE.md, README.md, docs/tools.md, plan.md because no validator matches them. The engine's declined items are only for the deleted files (CodeContextToolDefinition.swift, CodeIndexTool.swift, CodeNavigationTool.swift, CodeSearchTool.swift and their three test files). The rebase resolution (derivedFieldMarks() reads markOperationSets for both the live graph init and schemaOnlyGroup(), CodeContextToolDefinition removed, theMarksAreTheMarksOfTheOperationSetsOverALiveGroup) produced no findings.
    - next: held for the step 5 release, so the card stays in `review`, not `done`. Push the step-5 branches and merge when the coordinator releases step 5.
  timestamp: 2026-12-10T15:07:35.224881+00:00
- actor: claude-code
  id: 01m9g952hh5ygecf62q7t4k5vr
  text: |-
    ### test — green
    - evidence: branch `step5-old-tools` head 1e311fb (on code-tool 4ab88dd / main 19fecfa). `/tmp/sah-build swift test` — 1424 tests in 126 suites passed, 0 failed, 0 skipped, status 0; `swift test --package-path IntegrationTests` (venv on PATH) — 25 tests in 18 suites passed, 0 failed, 0 skipped, status 0; `swift build` — Build complete, status 0; `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift` — status 0, no output. Only warning in every run: the CLAUDE.md-allowed mlx-swift_Cmlx.bundle "missing creator for mutated node". No fix needed, no commit; head stays 1e311fb.
    - next: held in review for the step 5 release (merge at release, coordinator sends consumer mapping).
  timestamp: 2026-12-10T15:29:06.097001+00:00
- actor: claude-code
  id: 01m9gqcv5853w8sxmwd8z20q5y
  text: |-
    ### held — waits for the step 5 release (gate ^8a7xmg0)
    - Done and reviewed clean on branch `step5-old-tools` (head 1e311fb, green on main 19fecfa: 1424 unit, 25 integration). Consumers have the op mapping (/tmp/sah-shared/codecontext-step5-mapping.md).
    - Moved out of `review` to `todo`; it already depends on ^8a7xmg0 (coordinator, 2026-12-10). At the release: merge the branch, then this card closes.
  timestamp: 2026-12-10T19:38:00.744312+00:00
depends_on:
- 01M9ASC815NC2BN75KW8A7XMG0
- 01M9ASBVNXHZ2ADE5Q39YPD2YH
position_column: done
position_ordinal: ffc280
title: 'Step 5 (HELD): tell ACPAgent and Multitool when the old code tools go'
---
HELD until the coordinator releases step 5. Part of ^qyba2gf.

At step 5 the host addresses only the one endpoint `sah` and the old direct tools go. This package's consumers of the old tools:
- FoundationModelsACPAgent `Sources/FoundationModelsACPAgent/Tools/ToolCatalog.swift` mounts `CodeContextTools.make(context:)` as the group `code_context` (`tools.code_context.<verb>`), and its skills templates use `codeContext`.
- FoundationModelsMultitool `Sources/FoundationModelsMultitool/MultiTool+ForgivingBindings.swift` names `listSymbol` and `searchSymbol`.

- [x] Remove `code_search`, `code_navigation`, `code_index` from `CodeContextTools.make` once the generated `code` noun tool is mounted by the host. (Done on branch `step5-old-tools`, not merged: merge at the step 5 release.)
- [ ] Send each consumer the list of the old op strings and their new GraphQL field or `code` tool op, before the removal lands on `main`. (The list is written in the card comment "Mapping for consumers" and in docs/tools.md; sending it is the coordinator's step.) #cross-repo #tools