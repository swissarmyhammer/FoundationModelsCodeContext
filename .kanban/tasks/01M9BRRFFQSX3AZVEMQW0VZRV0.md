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
- actor: claude-code
  id: 01m9ck44qg26g0vazsf57gnab9
  text: |-
    ### review — findings
    - evidence: `review sha HEAD~1..HEAD` (882b74e): 11 findings (11 confirmed, 3 refuted, 0 failed). Sources/FoundationModelsCodeContext/Tools/Search/GetSymbolOperation.swift:20, Sources/FoundationModelsCodeContext/Tools/Search/SearchCodeOperation.swift:23, Sources/FoundationModelsCodeContext/Tools/Search/SearchSymbolOperation.swift:23, Tests/FoundationModelsCodeContextTests/CodeToolTests.swift:162, :215, :240, :297, Tests/FoundationModelsCodeContextTests/OneBasedToolSurfaceTests.swift:117, Tests/FoundationModelsCodeContextTests/TestSupport.swift:418, :419, Tests/FoundationModelsCodeContextTests/ToolTestSupport.swift:164.
    - Every finding is on a line this commit added, so no drop rule applies. ARCHITECTURE.md and docs/tools.md matched no validator.
    - Validator gap: `code-hygiene` has no `dead-code-swift` rule (it has only `dead-code`, `-dart`, `-go`, `-python`, `-rust`, `-typescript`).
    - The changed shapes of the mounted `code_context` tools are the intended step-5 change (see the Ruling), not a finding.
    - next: implement the 11 findings on branch `code-tool`, then test, commit and review again.
  timestamp: 2026-12-09T05:06:23.600576+00:00
- actor: claude-code
  id: 01m9ck4vcmeedn99avx4a60kae
  text: |-
    ### finish iteration 1 — findings (on branch `code-tool`)
    - implement: changed — 21 files (CodeTool; three ops on pages, exposure .both, the noun `symbols`)
    - test: green — sah-build-first swift test 1346 passed; IntegrationTests 23 passed; lint clean; build ok (implement step's runs)
    - commit: 882b74e on branch `code-tool` (not main; see the Ruling)
    - review: findings — Tools/Search/GetSymbolOperation.swift:20, SearchCodeOperation.swift:23, SearchSymbolOperation.swift:23; CodeToolTests.swift:162, :215, :240, :297; OneBasedToolSurfaceTests.swift:117; TestSupport.swift:418, :419; ToolTestSupport.swift:164
  timestamp: 2026-12-09T05:06:46.804180+00:00
- actor: claude-code
  id: 01m9ckkhmqqsj532p7shpc1335
  text: |-
    ### implement — changed (review findings 2026-12-08 23:01, on branch `code-tool`)
    - The `query` @Guide text now has one constant, `CodeContextToolText.queryText`, in the new file `Sources/FoundationModelsCodeContext/Tools/CodeContextToolText.swift`. `ListPaging` is in FoundationModelsExtras, so the constant cannot sit beside it. All three ops use the constant.
    - TestSupport: the new private `parsedJSON(_:as:)` does the parse and the `#require`, and the new private `encodedJSON(_:as:)` encodes and then calls it. `toolObject`, `encodedObject` and `toolArray` all go through this path. The new `TestJSON.parsedObject(fromText:)` is the one parse helper for tool output. `ToolTest.expectEachPage`, `CodeToolTests.object` and OneBasedToolSurfaceTests call it.
    - OneBasedToolSurfaceTests: the `?? search` fallback is gone, so the test reads `search["items"]` only. The same either-shape fallback `?? grep` was in the same file, so it is gone too: `grep code` always gives `{matches ...}`.
    - CodeToolTests:
      - One parameterized descriptor-lookup test over (names, expected): the model forms, the declared names, the snippet names, and the singular `search symbol`.
      - One parameterized `searchSymbolsGivesAPageOfTheMatches(op:)` covers "search symbols" and "search symbol".
      - `withDetectedProjectsPage` is the one detect-projects setup.
      - Every refusal goes through one `Refusal` case (arguments, field, PageError) and one `expectRefusal` helper. The three static refusals are one parameterized test. The test of a cursor from another query builds a `Refusal` from its live cursor.
      - The page-item checks use the shared `ToolTest.expectEachPage`.
    - Card: the 8 original subtasks the diff already does are ticked, and so are all 11 findings. "Send the id" stays open, because it needs a commit.
    - Runs:
      - `sah-build-first swift test`: 1340 tests in 113 suites passed. That is 6 fewer test functions than before, because tests were merged into parameterized ones.
      - IntegrationTests: 23 tests in 16 suites passed.
      - `swift format lint -s -r Sources Tests`: clean.
      - `swift build --build-tests`: exit 0.
      - The only warning in every run was the allowed mlx-swift_Cmlx "missing creator" one.
    - Note: the first unit run failed to compile, because `#expect` cannot hold a `try` inside its comparison. The fix moved `toolArray` out to its own line.
    - next: review
  timestamp: 2026-12-09T05:14:48.343061+00:00
- actor: claude-code
  id: 01m9ckwp9kkhvrnc5ya6mw90a8
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (7c03445) — 0 findings, 0 confirmed, 0 refuted; 7 attempted, 0 failed; 8 files reviewed, 2 .kanban files excluded by .reviewignore. All 11 prior findings checked. Note: validator rule `code-hygiene/dead-code-swift` is unavailable (code-hygiene has dead-code, -dart, -go, -python, -rust, -typescript only).
    - next: orchestrator sends foundationmodelsmultitool-29 and swissarmyhammer-f0 the commit id and type name after the branch is pushed (the one unchecked subtask).
  timestamp: 2026-12-09T05:19:48.019321+00:00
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
  id: 01m9eqkh14pyvhdw36cvd9apqb
  text: |-
    ### implement — changed
    - evidence: code-tool rebased onto main 420d78b → head 679d1f7 (fd78968, 1a61d04, 2b52b57, f44d048, 5a292cd, 679d1f7). Conflicts were only in .kanban/tasks/01M9CQB14X6WTFQ2XH28JZ0CSK.{jsonl,md}, at d1721df and again at f094776. The jsonl is the union of both sides' lines in timestamp order. The md has the branch's comments, then main's "parked on main" comment, with the card in `done` as on the branch. CodeContextGraphTests.swift merged without a conflict and already uses main's `withGraph`. Fix commit 679d1f7: CodeToolPublicAPITests passes main's required `eventSource: nil`. `/tmp/sah-build swift test`: 1406 tests in 121 suites passed, and the only warning was the mlx "missing creator" one that CLAUDE.md allows. `swift format lint -s -r Sources Tests`: clean. Not pushed.
    - next: review
  timestamp: 2026-12-10T01:03:10.884210+00:00
- actor: claude-code
  id: 01m9eqqjan4reectgv9wb8q112
  text: |-
    ### test — green
    - evidence: `swift test --package-path IntegrationTests` (via /tmp/sah-build) — 25 tests in 18 suites passed, 0 failed, 0 skipped; `swift build` (incl. Examples) complete; `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift` clean; only warning is the allowed mlx "missing creator". Unit suite earlier: 1406 green.
    - next: review / commit
  timestamp: 2026-12-10T01:05:23.285672+00:00
- actor: claude-code
  id: 01m9evckb3mzc32c782erbvjg0
  text: |-
    ### test — green
    - evidence: head 66a365389cebeee0cf7b5ec5fb31e143bb09992f on code-tool (rebased onto main ef21885). /tmp/sah-build swift test: 1408 tests in 121 suites passed, 0 failed, 0 skipped. swift test --package-path IntegrationTests (venv PATH): 25 tests in 18 suites passed, 0 skipped. swift build (Examples): exit 0. swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift: exit 0, no output. Only warning printed is the CLAUDE.md allowed mlx-swift_Cmlx "missing creator". No code change, no commit needed.
    - next: review/commit as the caller decides
  timestamp: 2026-12-10T02:09:18.179179+00:00
- actor: claude-code
  id: 01m9f0g5qyqgz9mzat15qk2k0z
  text: |-
    ### waiting in review for step 5 (coordinator, 2026-12-09)
    Reviewed clean on branch `code-tool` (c5d58be, rebased on main ef21885, green 1408 unit / 25 integration). Held in `review` on main and on the branch so the board counts do not swing. Step 5 order: ACPAgent and Multitool stop binding the old code tools, then `code-tool` merges (^jj4qjdh). Not for a /finish re-review: nothing changes until then.
  timestamp: 2026-12-10T03:38:38.206041+00:00
- actor: claude-code
  id: 01m9ftks75kpmxa9h5y3xtzk1e
  text: |-
    ### test — green
    - evidence: code-tool head 6d1d41f, rebased onto main 4aa7328 (pins Extras 2ba803a, FolderWatch 7239247, mlx-swift 6ba624b, both Package.resolved). `/tmp/sah-build swift test` — status 0, 1416 tests in 125 suites passed, 0 failed, 0 skipped. `swift test --package-path IntegrationTests` (venv on PATH) — status 0, 25 tests in 18 suites passed, 0 failed, 0 skipped. `swift build` — status 0. `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift` — status 0. Only warning in each run is the CLAUDE.md-allowed mlx-swift_Cmlx.bundle "missing creator for mutated node". No SWIFT_BACKTRACE set. No code change, no commit.
    - next: review (step 5), then the cross-repo hand-off item.
  timestamp: 2026-12-10T11:14:59.429548+00:00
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

- [x] ONE `code` OperationTool (a public type; give its name to Multitool) with exactly those three operations, at tool exposure. Reuse the existing `@Operation` types; do not copy them.
- [x] The op name is `search symbols` (plural, as in the table). The noun table may keep `symbol` as the singular, with the plural resolved, so `search symbol` stays an alias.
- [x] Standard pages (`first`/`after`, the shared page shape) and the shared error codes.
- [x] `operationDescriptor(for:)`, so the host can look an operation up.
- [x] The short model form. Say what `ModelOperationName` gives for each op. The rule: `code({ op: "search code" })` keeps its noun where the noun is not the tool's noun. Write down the model form of `search symbols` and `detect projects`.
- [x] NOT mounted now. `CodeContextTools.make` keeps its three hand-written tools until step 5 (^jj4qjdh). Multitool mounts `code` at the mount step, so there is no host break.
- [x] The other operations (navigation, index, analysis) are GraphQL only. Their `exposure:` is the branch work of ^yye7mrt, not this card.
- [x] Tests: the tool's `op` choices are exactly the three; each op runs; the descriptor lookup works; the model form is as stated.
- [ ] Send foundationmodelsmultitool-29 and swissarmyhammer-f0 the commit id and the type name to mount. #cross-repo #tools

## Review Findings (2026-12-08 23:01)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 18 file(s) reviewed, 6 not reviewed.

> 4 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 4 file(s)

> 2 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `docs/tools.md` — no validator matches this file

- [x] `Sources/FoundationModelsCodeContext/Tools/Search/GetSymbolOperation.swift:20` `duplication/duplication` — The `query` @Guide description "Text to search for: a symbol name for `get symbol` and `search symbols`, or free text for `search code`." is copied verbatim into three operation files. The copies are the shared parameter description that the fused `code_search` schema keeps first, so any wording change must be made in three places or the schema descriptions drift apart. Extract the string to one shared constant next to `ListPaging` (for example `CodeContextToolText.queryText`) and reference it from the three `@Guide(description:)` sites. The test-side `queryDescription` copies are out of scope because this rule does not apply to test code.
- [x] `Sources/FoundationModelsCodeContext/Tools/Search/SearchCodeOperation.swift:23` `duplication/duplication` — The same `query` @Guide description string is repeated here, duplicating the copy in GetSymbolOperation.swift:20 and SearchSymbolOperation.swift:23. The copies must stay in lockstep for the fused schema to describe the parameter consistently. Replace the literal with the shared constant extracted for GetSymbolOperation.swift:20, and delete this copy.
- [x] `Sources/FoundationModelsCodeContext/Tools/Search/SearchSymbolOperation.swift:23` `duplication/duplication` — The same `query` @Guide description string is repeated here, duplicating the copies in GetSymbolOperation.swift:20 and SearchCodeOperation.swift:23. A wording change to the shared parameter would need three synchronized edits. Reference the shared constant extracted for GetSymbolOperation.swift:20 and delete this literal.
- [x] `Tests/FoundationModelsCodeContextTests/CodeToolTests.swift:162` `duplication/duplication` — The three descriptor-lookup tests repeat one body: map a list of op strings through `tool.operationDescriptor(for:)`, take `opString`, and compare the result with `declaredOperations`. They differ only in which list supplies the op strings. Three copies must stay in step with the lookup and its expected result. Replace the three tests with one parameterized test over the three op lists, for example `@Test(arguments:)` with the model forms, the declared names and the snippet names. Each case then checks that every name resolves to its declared operation.
- [x] `Tests/FoundationModelsCodeContextTests/CodeToolTests.swift:215` `duplication/duplication` — `theSingularSearchSymbolRunsSearchSymbols` repeats the body of `searchSymbolsGivesAPageOfTheMatches` line for line. The only difference is the op string ("search symbol" vs "search symbols"). The two tests will drift together when the page assertion changes, and the copy adds surface without adding a case. Parameterize the two tests over the op string, for example with a `@Test(arguments: ["search symbols", "search symbol"])` parameter, or a private helper `expectSearchSymbolsPage(op:)` that both tests call. Keep the one-line test names describing the behavior.
- [x] `Tests/FoundationModelsCodeContextTests/CodeToolTests.swift:240` `duplication/duplication` — `detectProjectsCountsTheProjects` repeats the setup of `detectProjectsGivesAPageOfTheProjects`: it writes the same Swift marker file, calls `context.detectProjects()`, and calls the tool with `["op": "detect projects"]`. Only the final assertion differs. A change to the marker or the call shape must be made in both copies. Move the marker write and the project detection into one helper, for example `withSwiftProjectTool(_ body:)`, that gives the tool, the context and the detected projects to the test body. Both tests then state only their own assertion.
- [x] `Tests/FoundationModelsCodeContextTests/CodeToolTests.swift:297` `duplication/duplication` — The refusal tests repeat one shape: call the tool with a bad argument, parse the object, and compare its `code` (or `correction`) with a `PageError` value. The tests differ only in the arguments and the expected value. Four copies must stay in step with the shared refusal format. Add one helper, for example `expectRefusal(of tool:, calling:, key:, expected:)`, and parameterize the refusal tests over the arguments and the expected `PageError` value. Each test then states only its input and the value it expects.
- [x] `Tests/FoundationModelsCodeContextTests/OneBasedToolSurfaceTests.swift:117` `completeness/public-output-contract` — The `search symbols` output moved to the standard page shape `{items nextCursor total}`, but this assertion accepts either shape via `?["items"] ?? search`. If the tool regressed to a bare array, or dropped the page wrapper, this line would still pass. The line-number check for `search symbols` therefore does not pin the new page contract it was edited to follow. This is a weaker form of the output-shape change the rule covers. Read the page shape only: `let items = try #require((search as? NSDictionary)?["items"] as? [NSDictionary])`, then find `helper` in `items`. Keep the `?? search` fallback out, since CodeToolTests already covers the page contract.
- [x] `Tests/FoundationModelsCodeContextTests/TestSupport.swift:418` `reuse/reuse` — `toolArray` repeats the encode-as-`ToolOutcome.success`-then-parse shape of the existing `toolObject` (line 403) and `encodedObject` (line 432). The only difference is the cast to `NSArray` instead of `NSDictionary`. Two parallel copies of the wrapper will drift apart, for example if the outcome envelope changes. Generalize the existing helper instead of adding a parallel one. For example, make a generic `encodedJSON<Value, Root>(_ value: Value) throws -> Root` (or take the cast type as a parameter) that `toolObject`, `encodedObject` and `toolArray` all call. Then `toolArray` becomes a one-line call to the shared helper.
- [x] `Tests/FoundationModelsCodeContextTests/TestSupport.swift:419` `duplication/duplication` — `toolArray(_:)` repeats the parse-and-require logic of `encodedObject(_:)` with only the cast changed (NSArray instead of NSDictionary). The two copies must stay in step if the parse or the `#require` message changes. Extract one generic helper, for example `static func parsedJSON<Parsed>(_ value: some Encodable, as type: Parsed.Type) throws -> Parsed`, and have `encodedObject` and `toolArray` each call it with their cast. Or make `toolArray` a one-line call to a shared `encodedJSON(_:)` that returns the `Any` and cast it in one place.
- [x] `Tests/FoundationModelsCodeContextTests/ToolTestSupport.swift:164` `duplication/duplication` — `expectEachPage` parses tool output as an `NSDictionary` with `JSONSerialization.jsonObject(with: Data(output.utf8)) as? NSDictionary`. The same parse is written in `CodeToolTests.object`, which returns the parsed object with `#require`, so the two copies differ only in whether a non-object output fails the test. Add one shared helper, for example `TestJSON.parsedObject(fromText:)`, that uses `#require`. Call it from `expectEachPage` and from `CodeToolTests.object`, so a non-object output fails the same way in both.