---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9etz820p7348kqddqnk3739
  text: |-
    Picked up on branch `numbers-required` (from main e10cda3). Extras main is now 2ba803a.

    Update: `swift package update FoundationModelsExtras` (root and IntegrationTests) moved only Extras 9969799 -> 2ba803a in both Package.resolved files; the diff of each before/after shows the one Extras revision line, so FolderWatch and mlx-swift did not move. Note: Package.resolved is gitignored in this repo (`.gitignore` line `Package.resolved`), so the pin is local only; Package.swift follows Extras `branch: main`.

    Extras log 9969799..2ba803a (Sources) that reaches us:
    - `GraphQLGate.check(schema: GraphQLGateSchema)` (1873f80).
    - `GraphQLEndpoint.nameHints` required, no default (d1e6c2e).
    - `ToolContext` public init and `MountSite` now REQUIRE `inlineSettleGrace:` (default `ToolMount.defaultInlineSettleGrace` = 6 removed), `correctiveRetryCap: Int?` (new) and `personNoticeSink: any PersonNoticeSink` (was optional; b87da43, 616868f). Extras offers `DroppingPersonNoticeSink()` for a host with no person (its own tests use it).
    - `OperationTool` lost `retryCap:` (default 2); the cap is now `ToolContext.current?.correctiveRetryCap`, nil = no cap. This repo never passed `retryCap:` (ToolSupport.makeOperationTool is the one OperationTool init).
    - `childSite(...)` signature unchanged: the child site inherits grace, cap and sink from the parent site.

    Discovery / deviation from the literal wording: `GraphQLGateSchema(endpoint: self)` cannot be called inside `CodeContextGraph.init` and stored in a `let`: `self` cannot be used before every stored property (also the new `gateSchema`) is initialized, and `init` already uses `self` (`group(marks:)`) to make the marks. `GraphQLGateSchema(endpoint:)` only does `buildSchema(source: endpoint.schema)`, and `schema` is `api.sdl`, so the init builds `GraphQLGateSchema(schema: try buildSchema(source: api.sdl))` one time and stores it in `let gateSchema`. Same schema, built one time; the difference: an SDL that does not build makes the init throw instead of a `GATE_CANNOT_CHECK` at each call (the init already throws "an error of the schema builder"). Not used: `GraphQLGateSchema(schema: api.schema.schema)` (the Graphiti-built schema): its custom scalars carry real parse functions, so variable coercion in the gate could differ from the SDL-built schema the gate used before.

    Tests take `graph.gateSchema` (internal, @testable), thus one build per graph and the same schema as the doors. RunContexts.modelRun states the old defaults as named constants (grace 6 s, cap 2) plus `DroppingPersonNoticeSink()`; childRun inherits them through `childSite`.
  timestamp: 2026-12-10T02:02:00.640703+00:00
- actor: claude-code
  id: 01m9etzck5s1wmrjjqwg3zz17b
  text: |-
    ### implement — changed
    - evidence: 5 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphTests.swift (new test theEndpointStatesTheHintsOfItsDoors: graph.nameHints == CodeContextGraph.nameHints, red as a conformance compile error first), Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift, Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift. `/tmp/sah-build swift test`: 1387 tests in 119 suites passed, 0 failures, only the allowed mlx-swift_Cmlx "missing creator" warning. Existing gate tests (UNKNOWN_CALLER denial at both doors, hinted correction) pass unchanged. `swift build --build-tests --package-path IntegrationTests`: builds, only the allowed warning. Extras 2ba803a in both Package.resolved; FolderWatch and mlx-swift unchanged.
    - next: review; then the last subtask (merge, ids to Extras and the coordinator). Card left in doing; nothing committed.
  timestamp: 2026-12-10T02:02:05.285445+00:00
- actor: claude-code
  id: 01m9ev4bbbksy8bznwf8rdx9k7
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1387 tests in 119 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests (venv PATH) — 25 tests in 18 suites passed, 0 skipped; swift build (Examples) exit 0; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift clean. Only warning: the allowed CLAUDE.md mlx-swift_Cmlx "missing creator".
    - next: review
  timestamp: 2026-12-10T02:04:47.851456+00:00
- actor: claude-code
  id: 01m9ev6qysa5g19tqmmnhc5yys
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (912d244) — 0 findings, 0 confirmed, 0 refuted; 5 files reviewed, 2 .kanban files excluded by .reviewignore.
    - checks: gateSchema is built once in CodeContextGraph.init from api.sdl (the same SDL as `schema` and as GraphQLGateSchema(endpoint:)), and gateDenial passes it. Both doors (execute and the viewer door) call gateDenial. Fails closed: `try buildSchema` is inside the throwing init, so no endpoint exists without a schema. The endpoint's `nameHints` returns Self.nameHints, which is what both doors and the gate pass; theEndpointStatesTheHintsOfItsDoors tests this. RunContexts: inlineSettleGrace 6 and correctiveRetryCap 2 each have a named constant, and the doc comment gives the source (Extras' former ToolMount.defaultInlineSettleGrace = 6 and OperationTool retryCap default = 2). Extras b87da43 removed both, and its diff confirms both values.
    - next: the merge/notify subtask belongs to the orchestrator.
  timestamp: 2026-12-10T02:06:06.297756+00:00
- actor: claude-code
  id: 01m9ev76fyta0s9hsqjh1x55ka
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — gate schema built once (init, fails closed by throwing); public nameHints; test run contexts state personNoticeSink / inlineSettleGrace (6 s) / correctiveRetryCap (2), sources: Extras' former defaults (b87da43)
    - test: green — Extras 2ba803a: swift test 1387/119; IntegrationTests 25/18, 0 skipped; examples build; lint clean
    - commit: 912d244 (branch numbers-required)
    - review: clean — 0 findings
    - merge: to main now.
  timestamp: 2026-12-10T02:06:21.182335+00:00
depends_on:
- 01M9EGCMGZJKGDET0HHY95CQQ7
position_column: done
position_ordinal: ffb480
title: 'Extras numbers-required (2ba803a): GraphQLGateSchema `schema:`, `personNoticeSink:`, GraphQLEndpoint `nameHints`'
---
Split from ^y95cqq7 (2026-12-09): Extras branch `numbers-required` (2ba803a) is not on Extras main yet; ^y95cqq7 merges the safety-required part (Extras main 9969799) now.

- [x] `GraphQLGate.check` requires `schema: GraphQLGateSchema`: build `GraphQLGateSchema(endpoint: self)` ONE time in CodeContextGraph.init and pass it at the doors' gate call (GraphQL/CodeContextGraph.swift) and in the tests' gate calls (CodeContextGraphFieldMarksTests, CodeContextGraphGateTests).
- [x] Required `personNoticeSink:` on `MountSite` and on `ToolContext`'s public init: Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift (modelRun, childRun) pass a test sink.
- [x] `GraphQLEndpoint` requires `nameHints: [String: String]` with no default: CodeContextGraph exposes its hints (CodeContextGraph.nameHints exists as a static).
- [x] `OperationTool` lost `retryCap:` (no use here; check).
- [ ] When Extras main has it: build on it, full run, review, merge, ids to Extras and the coordinator. #cross-repo