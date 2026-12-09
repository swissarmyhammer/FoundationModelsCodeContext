---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9chzygpenqvtrmk5v1d8ar0
  text: |-
    Picked up; research done (Extras bf71d33, Multitool main 15960952).

    - Multitool mount: `MultiTool.Builder.withOperationTool(noun: String, tool: any OperationDescribing)`. So the public type gives `make(context:) -> any OperationDescribing` (an `OperationTool<CodeContextToolContext>`; the context type stays internal).
    - `ModelOperationName.of(verb:noun:toolNoun:)` drops the noun when it has the same words as the tool noun in either number. In the tool `code`: `search code` -> op `search` (snippet `search`); `search symbols` -> `search symbols` (`searchSymbols`); `detect projects` -> `detect projects` (`detectProjects`). So the card's example `code({ op: "search code" })` is the declared name; the model form of `search code` is `search`. The declared name still runs on the model path (SHARED-SURFACES "The declared name and the model form").
    - `OperationResolver` resolves the singular and the plural of each noun in the alias pass, so `search symbol` runs `search symbols` with no alias entry. `code_search` has `nounAliases["symbols"] = "symbol"`; `symbols` becomes a real noun of that tool, so that entry goes (its own rule: no key is a real noun).
    - SHARED-SURFACES part 2 table: `code` row is `.both` for the three ops. Stating `.both` hides nothing from a model, so it is safe on main; the other 22 ops keep no statement (^yye7mrt).
    - Standard pages on the tool side (Extras `ListPaging`, `NounAliasTable.Search`): the tool names them `limit` and `cursor`, with `first` and `after` as aliases; the answer is `Page` (`items`, `nextCursor`, `total`). The shared codes are `PageError` (`INVALID_CURSOR`, `INVALID_PAGE_SIZE`), rendered as `CodedError.toolAnswer` (`{code, message, correction}`). Default page size 10 has its named source in `ListPaging.defaultSize`.
    - The three ops answer bare arrays today (`[SearchSymbolMatch]`, `[DetectedProject]`), which the Extras catalog check flags (`answersBareArray`). Pages fix that too. The ops are shared with `code_search`/`code_index`, so those tools answer pages too (no backward compatibility, ARCHITECTURE.md).
    - Page cutting reuses `CodeContextGraphPaging.page`/`uncountedPage` (the one page cutter of the package), with tool-own `PageList` names (the op string) so a tool cursor never opens an endpoint list.
  timestamp: 2026-12-09T04:46:37.590145+00:00
- actor: claude-code
  id: 01m9cjr566kg7ga81453hf74xf
  text: |-
    ### implement — changed
    - Public type for Multitool to mount: `CodeTool` (`Sources/FoundationModelsCodeContext/Tools/CodeTool.swift`). `CodeTool.name == "code"`, `CodeTool.operationNames`, `CodeTool.make(context: CodeContext<C>) -> any OperationDescribing`. It is not mounted, and `CodeContextTools.make` still gives its three tools.
    - Operations: it reuses `SearchCodeOperation`, `SearchSymbolOperation` (the noun is now `symbols`, so the op is `search symbols`) and `DetectProjectsOperation`. Each states `exposure: .both`, from the SHARED-SURFACES part 2 table. The facts stay `isReadOnly`. No other operation's exposure changed.
    - What `ModelOperationName.of(descriptors:inTool: "code")` gives:
      - `search code` → op `search`, snippet `search`. The noun goes because it is the tool's noun.
      - `search symbols` → op `search symbols`, snippet `searchSymbols`.
      - `detect projects` → op `detect projects`, snippet `detectProjects`.
    - Resolution: `operationDescriptor(for:)` finds each operation by its model form, its declared name and its snippet name. `search symbol` resolves to `search symbols` through the resolver's singular/plural pass. In `code_search`, the noun alias `symbols→symbol` was removed because `symbols` is now a real noun of that tool.
    - Pages: the three ops give the standard page (`items`, `nextCursor`, `total`; `search code` gives no total and adds `query` and `indexingProgress`). The params are `limit` and `cursor`, with aliases `first` and `after`. The cutting uses `CodeContextGraphPaging`, with the op string as the list name. A `PageError` becomes `ToolOutcome.coded`, which renders `CodedError.toolAnswer` (`INVALID_CURSOR`, `INVALID_PAGE_SIZE`). The `limit` alias was taken off `topK` and `maxResults`.
    - `code_search` and `code_index` share these op types, so they now give pages too.
    - Docs: `docs/tools.md` and `ARCHITECTURE.md` are updated. ARCHITECTURE.md gets a new section for the `code` noun tool and the tool pages.
    - Tests:
      - New: `CodeToolTests` (21 tests) and `CodeToolPublicAPITests` (2 tests).
      - Changed to the page shape: CodeSearchToolTests, CodeIndexToolTests, OneBasedToolSurfaceTests and ToolSupportTests.
      - CodeTool's tables were added to the alias-safety test and the docs test.
    - Runs:
      - unit `swift test`: 1346 tests in 113 suites passed.
      - IntegrationTests: 23 tests in 16 suites passed.
      - `swift format lint -s -r Sources Tests`: clean.
      - `swift build --build-tests`: complete.
      - The only warning is the allowed mlx-swift_Cmlx "missing creator" one.
    - Still open: send the commit id and the type name `CodeTool` to foundationmodelsmultitool-29 and swissarmyhammer-f0. This needs a commit, and this step does not commit.
    - next: review
  timestamp: 2026-12-09T04:59:50.854210+00:00
- actor: claude-code
  id: 01m9cjscc412b68vsnycqfjtdz
  text: |-
    ### Ruling (orchestrator): this card lands on a BRANCH, not on `main`
    The implementation reuses the shared `@Operation` types, as the card asked. That changes what the MOUNTED `code_context` tools (code_search, code_index) give a model today:
    - the noun `symbol` → `symbols`, so the snippet name `searchSymbol` → `searchSymbols`;
    - results become pages `{items nextCursor total}`;
    - `limit` becomes the page size, no longer a topK/maxResults alias.
    FoundationModelsMultitool main's `MultiTool+ForgivingBindings.swift` (`resultShapes`) reads exactly the old names and shapes: `code_context.searchSymbol` → `symbols`, `searchCode` → `hits`, `getSymbol` → `symbols`. So merging to main would break another package's main, and that waits by the coordinator's rule.
    Plan: commit on branch `code-tool`, run the test and review gates there, push the branch, and send the branch id plus the type name `CodeTool` to foundationmodelsmultitool-29 and swissarmyhammer-f0. The merge to main comes at step 5, together with Multitool's binding update and the removal of the old direct tools (^jj4qjdh).
  timestamp: 2026-12-09T05:00:30.980819+00:00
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