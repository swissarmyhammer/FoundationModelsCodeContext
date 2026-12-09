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
depends_on:
- 01M9E3W1C8B9SHKQF6ZACYEQWT
position_column: doing
position_ordinal: '8580'
title: Extras `GraphQLGate.check` requires `refusesUnknownCaller:` — update CodeContextGraphFieldMarksTests
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras main 2dc506a makes `refusesUnknownCaller: Bool` a REQUIRED argument of `GraphQLGate.check`.

- [x] Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift:93 — add `refusesUnknownCaller: false`; search Sources, Tests and IntegrationTests for every other `GraphQLGate.check` call and decide the right value for each (Extras gives `false` for this test line).
- [ ] Direct-door gate (coordinator, /tmp/sah-shared/direct-endpoint-gate.md, 2026-12-09). Today `CodeContextGraph.execute` (Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift:167) and `subscribe` (:188) call `api.respond`/`api.subscribe` with NO `GraphQLGate.check`, so a host that calls this endpoint directly goes around the gate that the composed `sah` endpoint runs. Make each public door run `GraphQLGate.check(..., endpoint: self, viewer: viewer, checks: <the standard field checks>, refusesUnknownCaller: true)` before it runs the document; on a denial return the GraphQL error response and apply nothing. Use Extras' own way to learn a child run / root model run (read GraphQLGate in .build/checkouts/FoundationModelsExtras: `isChildRun`, `ToolContext.current`). The gate fails closed for what it cannot resolve.
- [ ] Test the four origins on ONE mutation (e.g. `rebuildIndex` or `stopLanguageServers`) through the DIRECT door `execute`: a person with a viewer, a root model run (ToolContext set), a child run, an unknown caller (no viewer, no ToolContext, not a child). Only the unknown caller gets `UNKNOWN_CALLER`, and nothing is applied (the operation is not called).
- [ ] Full run, review, merge to main, send the id to Extras, foundationmodelsacpagent-76 and the coordinator.

The coordinator's point 3 (the watch service as a safety value) is card ^4dn9tr9 (one shared FolderWatcher), right after this one. #cross-repo