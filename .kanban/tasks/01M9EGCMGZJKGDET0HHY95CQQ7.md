---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9egdbjvw2mayagv99r949ga
  text: |-
    ### source of personOnly / parentOnly — asked (2026-12-09)
    - Extras: docs/SHARED-SURFACES.md states personOnly only for `answer` (lines 964-966); no per-noun mutation table. The values are the owner's statement with a reason.
    - Asked the coordinator with a recommendation: personOnly false for all 3; parentOnly false for startLanguageServers, true for stopLanguageServers and rebuildIndex (shared session state). Waiting for the answer; it becomes the source.
  timestamp: 2026-12-09T22:57:28.667447+00:00
- actor: claude-code
  id: 01m9ege7bpcbvtf67bsvrd5gws
  text: |-
    ### source recorded — /tmp/sah-shared/model-change-table.md (coordinator's ruling, 2026-12-09)
    - startLanguageServers: personOnly false / parentOnly false; stopLanguageServers: false / true; rebuildIndex: false / true.
    - Condition for start: with a model as the caller it installs a server ONLY when the person's `tools.codeContext.autoInstall` setting is on.
    - What holds today: an install happens only in LspSupervisor.triggerAutoInstallIfNeeded (Sources/FoundationModelsCodeContext/LSP/LspSupervisor.swift:314: `guard autoInstall.isEnabled, spec.installer != nil`). The policy is per context, given by the host; the caller (model or person) is not looked at. BUT it has defaults that turn installs ON when a host omits it: `LspAutoInstall.init(isEnabled: Bool = true)` (LSP/ServerInstaller.swift:180) and `autoInstall: LspAutoInstall = LspAutoInstall()` on CodeContext.init (CodeContext.swift:266, :1499), CodeContextManager.init (CodeContextManager.swift:155, :512) and LspSupervisor.init (LspSupervisor.swift:165, :695).
    - Added to this card: make `autoInstall` REQUIRED (no default) on those inits and `isEnabled` without default, so the host states it from the person's setting; ACPAgent passes `tools.codeContext.autoInstall`. A named break for ACPAgent.
  timestamp: 2026-12-09T22:57:57.110847+00:00
- actor: claude-code
  id: 01m9egh4248aabgrx1r56d22w2
  text: |-
    ### rule from Extras (2026-12-09), /tmp/sah-shared/model-change-table.md
    - `personOnly: true` and `parentOnly: true` are the DEFAULT for a mutation; `false` only with a one-line reason in the code.
    - Person only: a mutation that grants a capability, touches a secret, changes a setting or rule, or adds or removes a server, marketplace, agent, skill or schedule.
    - Before the merge: paste the output of `GraphQLCatalogGroupConformance.modelChanges(of:)` beside our three rows in that file.
    - Open question to the coordinator: startLanguageServers may INSTALL a language server (auto-install) — does "adds a server" cover it? The ruling says personOnly false, gated by the person's autoInstall setting.
    - Extras `safety-required` is now 19dcc69 (docs only).
  timestamp: 2026-12-09T22:59:32.036071+00:00
- actor: claude-code
  id: 01m9eghx2zbb57rjh26jfcsvm4
  text: |-
    ### corrected ruling for startLanguageServers (coordinator, 2026-12-09; row 12 of /tmp/sah-shared/model-change-table.md, already updated by the coordinator)
    An install from the network is the grant of a capability. startLanguageServers stays personOnly false / parentOnly false, BUT:
    - [ ] When the caller is a model (no viewer), start NEVER installs a missing server: it answers which server is not installed, with a correction (a person can install it, or it installs at the next session start when the person's `autoInstall` setting is on).
    - [ ] An install happens only (a) at the session's start by the host under the person's `autoInstall` setting, or (b) when a PERSON (a viewer) runs start.
    - [ ] Tests: a model's start with a missing server calls the installer 0 times and names the server; a person's start installs when the setting is on (and not when it is off).
    Facts found: a missing server is told from a stopped one today — the daemon state `.notFound` (LSP/LspSupervisor.swift:315). The viewer does NOT reach the resolver today: `CodeContextGraph.execute(..., viewer _:)` ignores it and makes an empty `CodeContextGraphContext()`; the viewer (or "is a person") must be threaded into the context and on to the start operation / supervisor.
  timestamp: 2026-12-09T22:59:57.663039+00:00
- actor: claude-code
  id: 01m9egjb3at2mpg8xrfh5ekb8w
  text: The start/install rule and the autoInstall defaults are split out to ^a1tsvzd (no Extras dependency; it goes before the window). This card keeps the marks (personOnly/parentOnly with one-line reasons), the other required values, and the modelChanges(of:) paste.
  timestamp: 2026-12-09T23:00:12.010018+00:00
- actor: claude-code
  id: 01m9ej8jhr5g2rkyf85g24yfj5
  text: |-
    ### also: Extras `numbers-required` 8a4fddc (after safety-required)
    - `GraphQLGate.check` requires `schema: GraphQLGateSchema`: build `GraphQLGateSchema(endpoint: self)` ONE time in CodeContextGraph.init and pass it at the doors' gate call (CodeContextGraph.swift ~244) and in the test (CodeContextGraphFieldMarksTests ~95, CodeContextGraphGateTests).
    - `OperationTool` lost `retryCap:` (no use found in this repo by `git grep retryCap`).
  timestamp: 2026-12-09T23:29:49.112011+00:00
- actor: claude-code
  id: 01m9ejc550ewrsrcvhctcjeapz
  text: |-
    ### marks — FINAL source: /tmp/sah-shared/model-change-rule.md (replaces the earlier rulings), rows 13-15 of model-change-table.md
    - startLanguageServers, stopLanguageServers, rebuildIndex: personOnly false, parentOnly false — the behaviour of main before 2026-12-09 (no gate on the code endpoint then; a model and a child run could run all three). Do not narrow.
    - The one-line reason in the code for each `false`: "as before 2026-12-09: a model/child run could run it (D100 (a))".
    - parentOnly true for stop/rebuild is a FOR THE USER row, not built.
    - Paste modelChanges(of:) output beside rows 13-15 before the merge.
  timestamp: 2026-12-09T23:31:46.464853+00:00
- actor: claude-code
  id: 01m9eqt23ed052kxjex2jdnsak
  text: |-
    ### Extras `numbers-required` is now 2ba803a (2026-12-09)
    - Required `personNoticeSink:` on `MountSite` and on `ToolContext`'s public init → our test helpers Tests/.../Support/RunContexts.swift (modelRun, childRun) must pass it (a test sink).
    - `GraphQLEndpoint` requires `nameHints: [String: String]` with no default (the hints we pass to `respond`): `CodeContextGraph` conforms → expose `nameHints` (CodeContextGraph.nameHints already exists as a static; add the instance requirement).
    - Plus the earlier items: `GraphQLGateSchema(endpoint: self)` built once in CodeContextGraph.init and passed as `schema:`; no `retryCap:` use here.
  timestamp: 2026-12-10T01:06:44.974149+00:00
- actor: claude-code
  id: 01m9erc2mvnvfswt344ern8613
  text: |-
    ### picked up on Extras main 9969799 (2026-12-09)
    - `swift package update FoundationModelsExtras` (root and IntegrationTests): Extras fcac2a8 → 9969799 in both Package.resolved; FolderWatch 7239247 and mlx-swift 6ba624b did not move (diff of Package.resolved shows the Extras line only). Package.resolved is gitignored here, so the move shows in no diff.
    - numbers-required (2ba803a) is NOT an ancestor of 9969799 → `schema:` (GraphQLGateSchema), `personNoticeSink:`, GraphQLEndpoint `nameHints` stay OPEN on this card.
    - Compiler breaks at 9969799 (source): CodeContextGraph+Group.swift `derivedFieldMarks` (personOnly/parentOnly sets) and `nestedMarks` (`GraphQLFieldMark(operations:)` now needs both words; nested fields are not root fields → `GraphQLFieldMark.query(operations:)`, same values as before: externalViewer true, both flags false). Tests: RunContexts.swift `RunPlane(userPresence:)` (×2), `GraphQLGate.check(isChildRun:)` in CodeContextGraphFieldMarksTests and CodeContextGraphGateTests.
    - Already stated, compile as they are: the door's gate call (isChildRun from ToolContext.current?.parentSessionID), `api.respond/subscribe(nameHints:)`. No GraphQLTool(checks:) or CatalogTags use in this repo (git grep).
  timestamp: 2026-12-10T01:16:35.355488+00:00
- actor: claude-code
  id: 01m9ert96441z6p9nf2kphk51y
  text: |-
    ### implementation landed on Extras main 9969799 (not committed)
    - Marks: `CodeContextGraph.mutationCallers` (CodeContextGraph+Group.swift) states, for each of startLanguageServers, stopLanguageServers and rebuildIndex, `MutationCallers(personOnly: false, parentOnly: false)`, each with the one-line reason `// As before 2026-12-09: a model and a child run could run it; D100 (a).` (source: /tmp/sah-shared/model-change-rule.md). `extraMutationFields` is now the sorted keys of that table, so a new mutation cannot reach the group without stating its callers. `personOnlyMutations` / `parentOnlyMutations` (both empty) go to `derivedFieldMarks(personOnly:parentOnly:)`. Nested (non-root) field marks use `GraphQLFieldMark.query(operations:)`: the same values as the old `init(operations:)`. Nothing a model or a child run could do is narrowed.
    - Tests: RunContexts states `RunPlane(userPresence: .headless)` for the model run and for the child session (no user in a test to answer a question; a child run has no user of its own). Gate calls in the tests state `isChildRun: false`. New `theMutationMarkStatesThatAModelAndAChildRunCanRunIt(coordinate:)` (statesCallerRule, !personOnly, !parentOnly, ×3). `aKnownCallerRunsTheMutation(origin:mutation:)` now runs each of the 3 mutations from a person, a root model run and a child run through `execute` (9 cases), counting the operation call. The spy fake is renamed StopSpyOperating → MutationSpyOperating and counts starts and rebuilds too (its error case `notTheStop` → `notGiven`).

    ### modelChanges(of:) of the `code` group — paste beside rows 13-15 of /tmp/sah-shared/model-change-table.md
    (CodeContext `safety-required` working tree on df9e882, Extras main 9969799)
    ```
    A model may change Mutation.rebuildIndex in the group code (rebuild index, get status); a child run can too.
    A model may change Mutation.startLanguageServers in the group code (start lsp); a child run can too.
    A model may change Mutation.stopLanguageServers in the group code (stop lsp); a child run can too.
    ```
    (from a scratch test, deleted after the run)

    ### still open: Extras numbers-required (2ba803a is not on Extras main 9969799)
    `schema:` (GraphQLGateSchema built once in CodeContextGraph.init), `personNoticeSink:` in RunContexts, `GraphQLEndpoint.nameHints` on CodeContextGraph — a subtask on the description; do it after numbers-required merges to Extras main.
  timestamp: 2026-12-10T01:24:20.804946+00:00
- actor: claude-code
  id: 01m9ertegmret0jga7es8chxz8
  text: |-
    ### implement — changed
    - evidence: 5 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift, Tests/FoundationModelsCodeContextTests/Support/MutationSpyOperating.swift (renamed from StopSpyOperating.swift), Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift. `/tmp/sah-build swift test`: 1386 tests in 119 suites passed, 0 failures, only the allowed mlx-swift_Cmlx warning; `swift build --build-tests --package-path IntegrationTests` clean except the same warning. Extras 9969799 in both Package.resolved; FolderWatch 7239247 and mlx-swift 6ba624b unchanged.
    - next: /review. numbers-required items stay open (not on Extras main); modelChanges(of:) output is in the comment above for rows 13-15.
  timestamp: 2026-12-10T01:24:26.260671+00:00
- actor: claude-code
  id: 01m9erzqx99w1btpj3h7awm6bj
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1386 tests in 119 suites passed; swift test --package-path IntegrationTests (venv PATH) — 25 tests in 18 suites passed; swift build (Examples) complete; swift format lint -s clean. Only warning is the CLAUDE.md allowed mlx "missing creator". Zero failures, zero skips.
    - next: review/commit
  timestamp: 2026-12-10T01:27:19.721656+00:00
- actor: claude-code
  id: 01m9es038y4d2vnt6zdfy7ngyw
  text: |-
    ### scope
    The numbers-required items (schema:, personNoticeSink:, GraphQLEndpoint.nameHints, retryCap) are split to ^nr? — see the new card that depends on this one; this card merges the safety-required part on Extras main 9969799. modelChanges(of:) output is pasted into /tmp/sah-shared/model-change-table.md beside rows 13-15.
  timestamp: 2026-12-10T01:27:31.358371+00:00
- actor: claude-code
  id: 01m9es05m249xa3sabr1d3mz3z
  text: 'Correction: the numbers-required card is ^vsgbvb9.'
  timestamp: 2026-12-10T01:27:33.762362+00:00
- actor: claude-code
  id: 01m9es3ed319yn89s6tw91t4t7
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (86f7e1b) — 1 finding (1 confirmed, 0 refuted): Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift:67 duplication/duplication. Five code-hygiene Swift rules declined the renamed-away path Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift (now MutationSpyOperating.swift). Narrowing check against /tmp/sah-shared/model-change-rule.md: startLanguageServers, stopLanguageServers, rebuildIndex each personOnly: false, parentOnly: false, each with its reason comment (as before 2026-12-09; D100 (a)); nested fields marked as query marks; nothing a model or child run could do is narrowed.
    - next: fix the duplication finding in CodeContextGraph+Group.swift (one helper for personOnlyMutations / parentOnlyMutations), then re-review.
  timestamp: 2026-12-10T01:29:21.059979+00:00
- actor: claude-code
  id: 01m9es3sedvg8a7c36zp3f6b85
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — mutation marks personOnly/parentOnly false with reasons; RunPlane(userPresence:); isChildRun; tests for 3 origins × 3 mutations
    - test: green — Extras 9969799: swift test 1386/119; IntegrationTests 25/18, 0 skipped; examples build; lint clean
    - commit: 86f7e1b (branch safety-required)
    - review: findings — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift:67 (personOnly/parentOnly set builders duplicated)
    - note: 5 Swift validators skipped the renamed MutationSpyOperating.swift (old path); the next review also reviews that file directly.
  timestamp: 2026-12-10T01:29:32.365897+00:00
- actor: claude-code
  id: 01m9esb2e6az4qvh5hae4tegqq
  text: |-
    ### finding fixed — CodeContextGraph+Group.swift duplication
    - `personOnlyMutations` and `parentOnlyMutations` are now `mutations(where: \.personOnly)` / `mutations(where: \.parentOnly)` through one documented helper `private static func mutations(where flag: KeyPath<MutationCallers, Bool>) -> Set<String>`. No other copy of that filter shape is in the file (grep of `Set(...filter` over Sources/Tests: only ProjectDetector.swift, a different shape).
    - MutationSpyOperating.swift (renamed from StopSpyOperating.swift; five tool rules skipped it last review): read against docs, magic numbers, idioms, function length, disallowed constructs; `review file` with the code-hygiene validator (7 rules, the five tool rules included) gave 0 findings, 0 failed, 0 skipped. No edit needed. The repeated `await calls.increment(); throw Unsupported.notGiven` bodies were there before the rename (StopSpyOperating), so they are pre-existing test code.
  timestamp: 2026-12-10T01:33:30.950690+00:00
- actor: claude-code
  id: 01m9esb4w3jwt1dmzhn9cwn6xz
  text: |-
    ### implement — changed
    - evidence: 1 file — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift. `/tmp/sah-build swift test --filter 'CodeContextGraph'`: 180 tests in 9 suites passed; `/tmp/sah-build swift test`: 1386 tests in 119 suites passed, 0 failures; only warning the CLAUDE.md-allowed mlx-swift_Cmlx "missing creator"; `swift format lint -s -r Sources Tests`: clean (exit 0). Finding CodeContextGraph+Group.swift:67 flipped to [x]. MutationSpyOperating.swift: 0 code-hygiene findings, unchanged.
    - next: /review (card stays in doing).
  timestamp: 2026-12-10T01:33:33.443691+00:00
- actor: claude-code
  id: 01m9esbht1yw6m2p2g0dkyrxr1
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1386/119 passed (implement step's full run); swift format lint clean. IntegrationTests not re-run: a behaviour-preserving refactor of how the marks' sets are built; 25/25, 0 skipped on 86f7e1b.
    - next: commit, review HEAD~1..HEAD + review file MutationSpyOperating.swift
  timestamp: 2026-12-10T01:33:46.689118+00:00
- actor: claude-code
  id: 01m9esf3957xykk4tybg5cg7q4
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (305c4b7): 0 findings (attempted 7, failed 0, skipped 0; 1 file reviewed, 2 .kanban files ignored). `review file Tests/FoundationModelsCodeContextTests/Support/MutationSpyOperating.swift`: 0 findings (attempted 7, failed 0, skipped 0; no declined rules, so the five Swift code-hygiene rules read the renamed file). Prior finding CodeContextGraph+Group.swift:67 (duplication/duplication) is resolved: `personOnlyMutations` and `parentOnlyMutations` both call `mutations(where:)` with a key path; the item was already checked.
    - next: task moved to done. Out of this scope and still open: numbers-required (^vsgbvb9), the model-change table paste, and the full run / merge / notify subtask.
  timestamp: 2026-12-10T01:35:42.885437+00:00
- actor: claude-code
  id: 01m9esffb5tfp68h9tvg8crwfk
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — one helper for the person-only / parent-only sets
    - test: green — swift test 1386/119; lint clean; IntegrationTests 25/25 on 86f7e1b
    - commit: 305c4b7 (branch safety-required)
    - review: clean — 0 findings; MutationSpyOperating.swift reviewed in full, 0 findings
    - remaining boxes: numbers-required → ^vsgbvb9; modelChanges(of:) output pasted into /tmp/sah-shared/model-change-table.md (done); merge to main now and the id to Extras and the coordinator.
  timestamp: 2026-12-10T01:35:55.237853+00:00
depends_on:
- 01M9EER4W7VGCSX08SKBMZ1W43
position_column: done
position_ordinal: ffb380
title: 'Extras safety-required (deb1c52): state every safety value — RunPlane userPresence, isChildRun, nameHints, mutation marks personOnly/parentOnly'
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09), the coordinator's safety audit. Extras branch `safety-required` deb1c52 (after the window 213c738) removes the defaults of: `RunPlane(userPresence:)`, `GraphQLGate.check(isChildRun:)`, `GraphQLTool.init(checks:)`, Extras `API.respond/subscribe(nameHints:)`, `CatalogTags.write/untag(check:)`; a MUTATION mark states `personOnly:` and `parentOnly:`; `derivedFieldMarks` needs `personOnly:` / `parentOnly:` sets. List: /tmp/sah-shared/extras-safety-breaks.md (a search; the compiler is final). Our lines (origin/main search):
- Tests/.../Support/RunContexts.swift:20, :31 — `RunPlane(userPresence:)`: state .interactive or .headless (a model run in a test: say which and why).
- Sources/.../GraphQL/CodeContextGraph.swift:250 — `GraphQLGate.check(isChildRun:)` is already passed (ToolContext.current?.parentSessionID != nil); check the call compiles.
- Tests/.../CodeContextGraphFieldMarksTests.swift:95 and CodeContextGraphGateTests.swift:239 — gate calls: state isChildRun / nameHints.
- Sources/.../GraphQL/CodeContextGraph+Group.swift:112, :127, :130, :150 — `derivedFieldMarks` and the mutation marks: state `personOnly:` / `parentOnly:` for each mutation (startLanguageServers, stopLanguageServers, rebuildIndex).
- Every `api.respond` / `api.subscribe` (CodeContextGraph.execute/subscribe) — `nameHints:` already passed; check.

- [x] Decide personOnly / parentOnly for each of our 3 mutations FROM A SOURCE: the contract table (Extras docs/SHARED-SURFACES.md) or the coordinator; do not guess. Record the source on the card.
- [x] Build on Extras main once it has deb1c52 (the coordinator's window); fix every compile error; tests for the marks (a person-only mutation refused for a model run, etc., if any are person-only).
- [ ] Extras `numbers-required` (NOT on Extras main 9969799; open until it lands): `GraphQLGateSchema(endpoint: self)` built once in CodeContextGraph.init and passed as `schema:` at the door's gate call and in the tests; `personNoticeSink:` on MountSite / ToolContext in Tests/.../Support/RunContexts.swift (a test sink); `GraphQLEndpoint.nameHints` instance requirement on CodeContextGraph.
- [ ] Paste the `modelChanges(of:)` output (in the comments) beside rows 13-15 of /tmp/sah-shared/model-change-table.md (the user does it).
- [ ] Full run, review, merge, ids to Extras and the coordinator. #cross-repo

## Review Findings (2026-12-09 19:27)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 6 file(s) reviewed, 4 not reviewed.

> 4 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 4 file(s)

> ⚠️ tool rule 'code-hygiene/disallowed-constructs-swift' declined an item — it judged the rest of the code, and this it could not judge:
> disallowed-constructs-swift found no file at Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift, so its constructs are unread

> ⚠️ tool rule 'code-hygiene/function-length-swift' declined an item — it judged the rest of the code, and this it could not judge:
> function-length-swift found no file at Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift, so its bodies are unread

> ⚠️ tool rule 'code-hygiene/idioms-swift' declined an item — it judged the rest of the code, and this it could not judge:
> idioms-swift found no file at Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift, so its declarations are unread

> ⚠️ tool rule 'code-hygiene/magic-numbers-swift' declined an item — it judged the rest of the code, and this it could not judge:
> magic-numbers-swift found no file at Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift, so its literals are unread

> ⚠️ tool rule 'code-hygiene/missing-docs-swift' declined an item — it judged the rest of the code, and this it could not judge:
> missing-docs-swift found no file at Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift, so its declarations are unread

- [x] `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift:67` `duplication/duplication` — `parentOnlyMutations` repeats the `personOnlyMutations` one-liner (line 63) with only the property name changed, so the two copies can drift apart. Two blocks that differ only by a value should be one function with an argument. Add one helper, e.g. `private static func mutations(where flag: KeyPath<MutationCallers, Bool>) -> Set<String> { Set(mutationCallers.filter { _, callers in callers[keyPath: flag] }.keys) }`, then define `personOnlyMutations = mutations(where: \.personOnly)` and `parentOnlyMutations = mutations(where: \.parentOnly)`. This is a small finding; the one-liner pair is minor, but it is an exact copy with one substituted name.
