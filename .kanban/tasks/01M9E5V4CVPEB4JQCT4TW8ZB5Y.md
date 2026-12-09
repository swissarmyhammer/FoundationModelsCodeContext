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
depends_on:
- 01M9E3W1C8B9SHKQF6ZACYEQWT
position_column: doing
position_ordinal: '8580'
title: Extras `GraphQLGate.check` requires `refusesUnknownCaller:` — update CodeContextGraphFieldMarksTests
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras main 2dc506a makes `refusesUnknownCaller: Bool` a REQUIRED argument of `GraphQLGate.check`.

- [x] Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift:93 — add `refusesUnknownCaller: false`; search Sources, Tests and IntegrationTests for every other `GraphQLGate.check` call and decide the right value for each (Extras gives `false` for this test line).
- [x] Direct-door gate (coordinator, /tmp/sah-shared/direct-endpoint-gate.md, 2026-12-09). Today `CodeContextGraph.execute` (Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift:167) and `subscribe` (:188) call `api.respond`/`api.subscribe` with NO `GraphQLGate.check`, so a host that calls this endpoint directly goes around the gate that the composed `sah` endpoint runs. Make each public door run `GraphQLGate.check(..., endpoint: self, viewer: viewer, checks: <the standard field checks>, refusesUnknownCaller: true)` before it runs the document; on a denial return the GraphQL error response and apply nothing. Use Extras' own way to learn a child run / root model run (read GraphQLGate in .build/checkouts/FoundationModelsExtras: `isChildRun`, `ToolContext.current`). The gate fails closed for what it cannot resolve.
- [x] Test the four origins on ONE mutation (e.g. `rebuildIndex` or `stopLanguageServers`) through the DIRECT door `execute`: a person with a viewer, a root model run (ToolContext set), a child run, an unknown caller (no viewer, no ToolContext, not a child). Only the unknown caller gets `UNKNOWN_CALLER`, and nothing is applied (the operation is not called).
- [ ] Full run, review, merge to main, send the id to Extras, foundationmodelsacpagent-76 and the coordinator.

The coordinator's point 3 (the watch service as a safety value) is card ^4dn9tr9 (one shared FolderWatcher), right after this one. #cross-repo