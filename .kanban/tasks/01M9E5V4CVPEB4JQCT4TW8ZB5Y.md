---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9e6kdp8wnmy9ezxcnf157x7
  text: 'Research: `/tmp/sah-build swift package update FoundationModelsExtras` (root and IntegrationTests) resolves Extras at main 2dc506a; FolderWatch stays 1d926be. Package.resolved is gitignored here, so the update leaves no diff. `git grep GraphQLGate` over Sources/Tests/IntegrationTests/Examples: one call, CodeContextGraphFieldMarksTests.theGateAllowsTheMutation. Extras log cf85f4b..2dc506a: the public API changes are GraphQLGate.check `refusesUnknownCaller:` (required, no default), DotfolderWatcher removed in favor of DotfolderWatch (we use neither), and DotfolderStack.Layer now Hashable (additive). Everything else is internal (Hosting holds, PooledGeneration start gate). Value `false`: the test calls with viewer nil, no ToolContext, not a child run. That is exactly the unknown-caller case, so `true` would deny every mutation with UNKNOWN_CALLER (rule 3) before the mark rules run, and the test would stop checking UNMARKED_MUTATION (rule 6). Extras'' doc says: "`false` is for a test of another rule."'
  timestamp: 2026-12-09T20:06:01.672077+00:00
- actor: claude-code
  id: 01m9e79r8cvqq8179wwf79smfa
  text: |-
    Implementation: before the edit, `swift test --filter CodeContextGraphFieldMarksTests` failed to compile with `missing argument for parameter 'refusesUnknownCaller' in call` in CodeContextGraphFieldMarksTests.swift (the only real error; the other test files of that compile batch failed only through it). Added `refusesUnknownCaller: false` to theGateAllowsTheMutation, plus a doc sentence saying why the rule is off. No other `GraphQLGate.check` call exists in Sources, Tests, IntegrationTests or Examples, and no other Extras API change since cf85f4b touches this repo. The package update (Extras at 2dc506a, FolderWatch at 1d926be) is done. The second subtask stays open for review, merge and sending the id to Extras and the coordinator. Note for the next agent: a `pgrep -f` wait loop matches its own command line; the two wait loops I stopped were mine, not build runs.

    ### implement — changed
    - evidence: 1 file — Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift; `/tmp/sah-build swift test`: 1365 tests in 117 suites passed, 0 failures, only the allowed mlx-swift_Cmlx missing-creator warning; theGateAllowsTheMutation passed 3 cases
    - next: /review, then merge, then send the id to Extras and the coordinator
  timestamp: 2026-12-09T20:18:13.388948+00:00
- actor: claude-code
  id: 01m9e8xkj8882kcvtvv0vncwqx
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test (root) — 1365 tests in 117 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests (venv PATH) — 23 tests in 16 suites passed, 0 failed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Package.swift — exit 0, no findings; only warning is the CLAUDE.md allowed mlx-swift_Cmlx "missing creator"
    - next: review/commit
  timestamp: 2026-12-09T20:46:32.520824+00:00
- actor: claude-code
  id: 01m9e94bj8y0x1a8gp2q0xm32m
  text: |-
    Research for the direct-door gate (Extras 2dc506a, read-only peers at origin/main):
    - `GraphQLTool.call` (Extras) is the model door: `GraphQLGate.check(..., viewer: nil, checks: checks /*default []*/, refusesUnknownCaller: true)` and on a denial returns `denial.responseJSON()`. That is Extras' own encoding; we use it.
    - Standard `checks:` = `[]` at package level: Extras has no public set of standard checks; `GraphQLTool` defaults to `[]`, Multitool's `unknownCallerRefusal` passes `[]`. The deny rules (`RuleGateFieldCheck`) are the host's: ACPAgent's `GraphQLTunnel.passGate` adds them in its own gate.
    - Child run: no new API. `GraphQLEndpoint.execute` has no child-run input. ACPAgent's `ChildAgentRun.isCurrent()` is `ToolContext.current?.parentSessionID != nil`; Multitool's `ComposedGraphQLGate.isChildRun` is a host value. The endpoint reads the same fact from `ToolContext.current`, so `parentOnly` marks would also hold at the direct door (this endpoint has none today).
    - The gate on a subscription: rule 3 (unknown caller) never refuses a feed (only MUTATION root fields). The external-viewer rule does: `Subscription.changes` has no external mark, so a viewer with `trust: .external` gets `EXTERNAL_CLIENT_NOT_ALLOWED`. That is the reachable denial path for `subscribe`; per `GraphQLEndpoint.subscribe` a document that cannot start gives a stream of one error response.
    - Multitool (origin/main) only applies the unknown-caller rule at its package doors (`unknownCallerRefusal`, checks []); this card asks for the full gate with `viewer`, so the external-viewer and mark rules apply too. ACPAgent's tunnel already runs the full gate with the real viewer for an endpoint with marks, so no client loses access it had through the tunnel.
    - A child `ToolContext` in a test: Multitool's `WorkLeaseFixtures.makeChild()` mounts a capture tool with `ToolMounting.makeWrapped(tool:site: context.childSite(...), configuration: .synchronous)` and reads `ToolContext.current` from inside. RunToCompletionRunner and DiscardingOperationEventSink are internal/test-only in Extras.
    - Existing tests that send a mutation with no caller: CodeContextGraphManagementTests (5 mutation tests through `CodeContextGraphTests.data(of:on:)`).
  timestamp: 2026-12-09T20:50:13.704168+00:00
- actor: claude-code
  id: 01m9eb1z62fcxws3jqanyd8ynb
  text: |-
    Implementation of the direct-door gate:
    - `CodeContextGraph.execute` and `subscribe` now call a private `gateDenial(...)` first: `GraphQLGate.check(query:variables:operationName:endpoint: self, viewer: viewer, checks: Self.fieldChecks /*[]*/, isChildRun: ToolContext.current?.parentSessionID != nil, refusesUnknownCaller: true)`. On a denial, `execute` returns `denial.responseJSON()` (Extras' encoding, the same as `GraphQLTool`) and runs no field. `subscribe` returns a stream of that one response, which then ends (the `GraphQLEndpoint.subscribe` contract for a document that cannot start). No public API changed: `isChildRun` is read the way ACPAgent's `ChildAgentRun.isCurrent()` reads it.
    - Subscription finding (it corrects my research note): the derived marks (`GraphQLFieldMark(operations:)`) default `externalViewer` to TRUE, so an external viewer CAN follow `changes`. The marks here have no person-only or parent-only field and the checks are [], so no rule refuses a real subscription document. The unknown-caller rule never refuses a feed. The denial `subscribe` can reach is a MUTATION document sent through that door; the test `anUnknownCallerGetsUnknownCallerThroughSubscribe` covers it. The source doc of `subscribe` says so.
    - Tests (CodeContextGraphGateTests, over the fake `StopSpyOperating`, which counts `stopLanguageServers()`): `aKnownCallerRunsTheMutation` for person / rootModelRun / childRun (stops == 1), `anUnknownCallerGetsUnknownCaller`, `theMutationOfAnUnknownCallerAppliesNothing` (stops == 0), and `anUnknownCallerGetsUnknownCallerThroughSubscribe`. RED before the gate: the two unknown-caller `execute` tests failed. RED for subscribe: I took the gate out of `subscribe` only for one run and the UNKNOWN_CALLER test failed; the file was then restored from a copy (cmp equal).
    - Dropped: a test that the mutation through `subscribe` applies nothing. It passed WITHOUT the gate, because the Graphiti subscribe path never runs a mutation document, so it proved nothing about the gate.
    - The child `ToolContext` comes from a real mounted call on `modelRun().childSite(...)` through `ToolMounting.makeWrapped(..., configuration: .synchronous)`, as in Multitool's `WorkLeaseFixtures.makeChild()` (Tests/.../Support/RunContexts.swift). `ULID` is not a test dependency here, so `.init()` gives the session ids.
    - Existing tests that were now refused got a proper caller: the 5 mutation tests in CodeContextGraphManagementTests send `as: CodeContextGraphTests.person` (new `viewer` parameter on `CodeContextGraphTests.run/data`, default nil for queries). SkillDocumentsTests.eachDocumentRunsWithTheShapeOfItsSelection (code-analyzing/SKILL.md's `rebuildIndex` document got UNKNOWN_CALLER) runs each document in `RunContexts.modelRun()`, because a model runs a skill document.
    - The type doc of `CodeContextGraph` no longer says "each client can call each query and each mutation"; it describes the gate of the direct doors.
    - ARCHITECTURE.md: there is no new module or dependency edge (the endpoint already depends on Extras' GraphQL layer).

    ### implement — changed
    - evidence: 8 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift (new), Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift (new), Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift (new), Tests/FoundationModelsCodeContextTests/CodeContextGraphTests.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphManagementTests.swift, Tests/FoundationModelsCodeContextTests/SkillDocumentsTests.swift (+ the card files). `/tmp/sah-build swift test`: 1369 tests in 118 suites passed, 0 failed, 0 skipped; only the allowed mlx-swift_Cmlx missing-creator warning. `swift format lint -s -r Sources Tests IntegrationTests/Package.swift Package.swift`: exit 0. The IntegrationTests package was not run: none of its sources names CodeContextGraph or execute.
    - next: /test (with the IntegrationTests package), then /review, then merge and send the id to Extras, foundationmodelsacpagent-76 and the coordinator (open subtask 4)
  timestamp: 2026-12-09T21:23:52.642325+00:00
- actor: claude-code
  id: 01m9ebk39mq9zwg1m4h8ky43yg
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1369 tests in 118 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests — 23 tests in 16 suites passed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Package.swift — exit 0, no findings; only warning is the CLAUDE.md allowed mlx-swift_Cmlx "missing creator". No code changes were needed.
    - next: review/commit
  timestamp: 2026-12-09T21:33:13.908779+00:00
- actor: claude-code
  id: 01m9ebveshtwxdb2hwb1ybadpd
  text: |-
    ### review — findings
    - evidence: review sha HEAD~2..HEAD (f14b652, 877949f) — 2 findings (2 confirmed, 0 refuted): Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift:137, Tests/FoundationModelsCodeContextTests/SkillDocumentsTests.swift:119 (both duplication/duplication). Security checks asked by the orchestrator: (1) parse/select failure — GraphQLGate.check returns nil, the door then calls api.respond/api.subscribe on the same document, which fails to parse/select and gives the normal GraphQL error with no field run; (2) a denial returns denial.responseJSON() (execute) or a one-element stream (subscribe) before api.respond/api.subscribe, so nothing is applied — CodeContextGraphGateTests asserts the stop spy count stays 0; (3) child-run detection `ToolContext.current?.parentSessionID != nil` is the same expression as ACPAgent's ChildAgentRun.isCurrent; (4) the only `refusesUnknownCaller: false` in Sources/Tests is CodeContextGraphFieldMarksTests, which the card and Extras' doc name as the test of another rule; the other changed tests give a known origin (person viewer or root model run), they do not turn the rule off.
    - next: implement the two duplication findings, then /review again; the last subtask (merge, send ids) stays the orchestrator's step after a clean review.
  timestamp: 2026-12-09T21:37:47.825851+00:00
- actor: claude-code
  id: 01m9ebvy345111ke81a16crvzf
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — field-marks test arg (f14b652); gate on execute/subscribe + four-origin tests (7 files)
    - test: green — swift test 1369/118; IntegrationTests 23/16, 0 skipped; lint clean
    - commit: f14b652, 877949f (branch gate-required)
    - review: findings — Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift:137, Tests/FoundationModelsCodeContextTests/SkillDocumentsTests.swift:119 (duplicated model-run wrapper)
    - security checks held: fails closed on parse failure (the API rejects the same document), denial applies nothing, child-run detection matches ACPAgent, no rule turned off.
  timestamp: 2026-12-09T21:38:03.492910+00:00
- actor: claude-code
  id: 01m9eby66pk1266zsnygkmv3fd
  text: 'Picked up the two duplication findings. Research: across Tests and IntegrationTests (excluding .build checkouts) the shape `ToolContext.$current.withValue(<context>) { <run a document on the graph> }` has exactly three copies: CodeContextGraphGateTests.run(_:on:from:) `.rootModelRun` and `.childRun`, and SkillDocumentsTests.eachDocumentRunsWithTheShapeOfItsSelection. Plan: in CodeContextGraphTests, beside `run(_:on:as:)`, add `run(_:on:in:)` (the one binding of `ToolContext.$current`, it calls `run(_:on:)`) and `runAsModelRun(_:on:)` (calls it with `RunContexts.modelRun()`). Gate test `.rootModelRun` -> `runAsModelRun`, `.childRun` -> `run(_:on:in: try await RunContexts.childRun())`; SkillDocumentsTests -> `runAsModelRun`. No production code changes; refactor of tests, kept green by the existing tests (aKnownCallerRunsTheMutation per origin, eachDocumentRunsWithTheShapeOfItsSelection).'
  timestamp: 2026-12-09T21:39:17.334775+00:00
- actor: claude-code
  id: 01m9ec9c3dxn3gew5vwavanhfp
  text: |-
    Implementation of the two duplication findings: `CodeContextGraphTests` now holds the one binding of `ToolContext.$current` for a document run, `run(_:on:in context: ToolContext)`, beside `runAsModelRun(_:on:)`, which calls it with `RunContexts.modelRun()`. CodeContextGraphGateTests `.rootModelRun` calls `runAsModelRun`, `.childRun` calls `run(_:on:in: try await RunContexts.childRun())`, `.person` is unchanged (viewer). SkillDocumentsTests.eachDocumentRunsWithTheShapeOfItsSelection calls `runAsModelRun`. `grep -rnF --exclude-dir=.build 'ToolContext.$current' Tests IntegrationTests` now finds only the helper. Both findings flipped to [x]. Refactor of tests only, so the existing tests are the guard: aKnownCallerRunsTheMutation (3 origins) and eachDocumentRunsWithTheShapeOfItsSelection (29 documents) pass.

    ### implement — changed
    - evidence: 3 files — Tests/FoundationModelsCodeContextTests/CodeContextGraphTests.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift, Tests/FoundationModelsCodeContextTests/SkillDocumentsTests.swift (+ card files). `/tmp/sah-build swift test --filter 'CodeContextGraph|SkillDocuments'`: 175 tests in 10 suites passed; `/tmp/sah-build swift test`: 1369 tests in 118 suites passed, 0 failed, 0 skipped; only the allowed mlx-swift_Cmlx missing-creator warning; `swift format lint -s` on the 3 files: exit 0.
    - next: /review again; then the last subtask (merge, send the id) stays the orchestrator's step.
  timestamp: 2026-12-09T21:45:23.821187+00:00
- actor: claude-code
  id: 01m9ec9x3kdq8fkm2aszb7pf82
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1369/118 passed, 0 failed, 0 skipped (implement step's full run on this tree); swift format lint -s -r Sources Tests IntegrationTests Package.swift exit 0. IntegrationTests not re-run: only unit-test files changed, which that package does not compile; it was 23/23 on 877949f with the same Sources.
    - next: commit, review HEAD~1..HEAD
  timestamp: 2026-12-09T21:45:41.235942+00:00
- actor: claude-code
  id: 01m9ecc4jfyxzp20jnehqd50xa
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (9c18f33) — 0 findings, 0 confirmed, 0 refuted (7 attempted, 0 failed); 3 files reviewed, 2 .kanban files ignored. Prior findings CodeContextGraphGateTests.swift:137 and SkillDocumentsTests.swift:119 are both checked and resolved: ToolContext wrapping now lives only in CodeContextGraphTests.run(_:on:in:) and runAsModelRun(_:on:).
    - next: orchestrator merges to main and sends the id to Extras, foundationmodelsacpagent-76 and the coordinator (last subtask).
  timestamp: 2026-12-09T21:46:54.415478+00:00
- actor: claude-code
  id: 01m9eccef603ryr7tmjpjjanh9
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 3 test files (one run-context helper)
    - test: green — swift test 1369/118, 0 skipped; lint clean; IntegrationTests not re-run (test-only change; 23/23 on 877949f)
    - commit: 9c18f33 (branch gate-required)
    - review: clean — 0 findings; both prior findings resolved
    - merge: to main now.
  timestamp: 2026-12-09T21:47:04.550743+00:00
depends_on:
- 01M9E3W1C8B9SHKQF6ZACYEQWT
position_column: done
position_ordinal: ffa980
title: Extras `GraphQLGate.check` requires `refusesUnknownCaller:` — update CodeContextGraphFieldMarksTests
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras main 2dc506a makes `refusesUnknownCaller: Bool` a REQUIRED argument of `GraphQLGate.check`.

- [x] Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift:93 — add `refusesUnknownCaller: false`; search Sources, Tests and IntegrationTests for every other `GraphQLGate.check` call and decide the right value for each (Extras gives `false` for this test line).
- [x] Direct-door gate (coordinator, /tmp/sah-shared/direct-endpoint-gate.md, 2026-12-09). Today `CodeContextGraph.execute` (Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift:167) and `subscribe` (:188) call `api.respond`/`api.subscribe` with NO `GraphQLGate.check`, so a host that calls this endpoint directly goes around the gate that the composed `sah` endpoint runs. Make each public door run `GraphQLGate.check(..., endpoint: self, viewer: viewer, checks: <the standard field checks>, refusesUnknownCaller: true)` before it runs the document; on a denial return the GraphQL error response and apply nothing. Use Extras' own way to learn a child run / root model run (read GraphQLGate in .build/checkouts/FoundationModelsExtras: `isChildRun`, `ToolContext.current`). The gate fails closed for what it cannot resolve.
- [x] Test the four origins on ONE mutation (e.g. `rebuildIndex` or `stopLanguageServers`) through the DIRECT door `execute`: a person with a viewer, a root model run (ToolContext set), a child run, an unknown caller (no viewer, no ToolContext, not a child). Only the unknown caller gets `UNKNOWN_CALLER`, and nothing is applied (the operation is not called).
- [ ] Full run, review, merge to main, send the id to Extras, foundationmodelsacpagent-76 and the coordinator.

The coordinator's point 3 (the watch service as a safety value) is card ^4dn9tr9 (one shared FolderWatcher), right after this one. #cross-repo

## Review Findings (2026-12-09 15:33)

> Scope: `review sha HEAD~2..HEAD` — reviewed the diffs only — lines this change added or modified. 8 file(s) reviewed, 10 not reviewed.

> 10 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 10 file(s)

- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift:137` `duplication/duplication` — The `.rootModelRun` and `.childRun` cases of `run(_:on:from:)` repeat the same body: `ToolContext.$current.withValue(...) { try await graph.execute(query: document, variables: [:], operationName: nil, viewer: nil) }`. Only the context value differs. Any change to how these calls are made must be applied in two places, and the two copies can drift apart. Extract one helper that takes the context as a value or an async closure, e.g. `runInContext(_ context: ToolContext, document:, graph:)`. Call it from both cases with `RunContexts.modelRun()` and `try await RunContexts.childRun()`. Keep the `.person` case, which uses a viewer and not a `ToolContext`.
- [x] `Tests/FoundationModelsCodeContextTests/SkillDocumentsTests.swift:119` `duplication/duplication` — The root-model-run wrapping, `ToolContext.$current.withValue(RunContexts.modelRun()) { try await CodeContextGraphTests.run(...) }`, is the same shape as the `.rootModelRun` case in CodeContextGraphGateTests. Each copy hard-codes how a model run is simulated, so a change to that setup has to be repeated in both places. Move the model-run wrapper into `CodeContextGraphTests` or `RunContexts`, for example `runAsModelRun(_:on:)`. Call it from this test and from the gate test's `.rootModelRun` case, so the wrapping is defined once.
