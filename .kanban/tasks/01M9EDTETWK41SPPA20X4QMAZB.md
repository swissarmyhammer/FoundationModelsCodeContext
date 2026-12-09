---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9eerrqfsjptm6pxryj923da
  text: |-
    Research (implement):
    - `swift package update FoundationModelsExtras` (root) and `--package-path IntegrationTests update FoundationModelsExtras`: Extras 2dc506a -> d694dea in both Package.resolved; FolderWatch stays 7239247 in both. Package.resolved is gitignored here, so the move is a local pin only (no tracked file changes).
    - Extras log 2dc506a..d694dea: 2c8dd06 (tests only), e12ebf8 (gate fails closed: GATE_CANNOT_CHECK; CHILD_RUN/PERSON_ONLY/UNMARKED_MUTATION/UNKNOWN_CALLER messages become person text, the coordinate moves to extensions.correction; new `nameHints:` argument of GraphQLGate.check, default none), 8368128 (test refactor), b29bb10 (GRAPHQL_PARSE_FAILED / GRAPHQL_VALIDATION_FAILED from the gate), d694dea (test rename). Only Sources change is GraphQLGate.swift; ChangeLog untouched (no ^yph8qd9 stop).
    - Doors: CodeContextGraph.execute / subscribe return `denial.responseJSON()` for any non-nil denial and call the engine only on nil -> no pass-through for any code.
    - Gap found: `gateDenial` does not pass `nameHints: Self.nameHints` to the gate. Wrong names are now denied by the gate before the engine (which had the hints), so the hinted corrections (`file`->`path`, `character`->`column`) would be lost: CodeContextGraphTests.theCorrectionOfAWrongArgumentNamesTheHintedName is expected to go red on d694dea.
  timestamp: 2026-12-09T22:28:45.423293+00:00
- actor: claude-code
  id: 01m9ef7zpam5vk2012jeetvzmw
  text: |-
    Implementation landed (uncommitted on gate-final):
    - Door fix: `CodeContextGraph.gateDenial` now passes `nameHints: Self.nameHints` to `GraphQLGate.check`. RED first: on d694dea without it, CodeContextGraphTests.theCorrectionOfAWrongArgumentNamesTheHintedName failed for all 5 hints (the gate, not the engine, now corrects wrong names). GREEN after. Docs of gateDenial state that a denial is final at the door for each code.
    - Confirmed (no code change needed): execute/subscribe return `denial.responseJSON()` for ANY non-nil denial and call the engine only on nil, so no code is passed through.
    - Spy: Support/StopSpyOperating.swift gains `calls`, a count of every operation call (each resolver calls one operation), beside `stops`.
    - Tests: CodeContextGraphGateTests has a `DeniedDocument` table (unparsed -> GRAPHQL_PARSE_FAILED, wrongFieldName `commnd` -> GRAPHQL_VALIDATION_FAILED, unknownCaller -> UNKNOWN_CALLER). Through execute: calls == 0, the code, and response == the gate's own `responseJSON()` byte for byte. Through subscribe: calls == 0, first response == the gate's response, and the stream ends after one response. Plus a test that the validation denial's `extensions.correction` names `"command"`. The three earlier unknown-caller tests (code via execute, stops == 0, code via subscribe) are folded into the table with stronger assertions (all calls, exact gate response).
    - Not watched red: the new parse/validation table tests passed on first run, because d694dea already gives those denials and the doors already return them. They characterize the dependency behavior; the byte-equality to the gate's response is what would catch a door that passed the document on to the engine.
    - No existing test asserted CHILD_RUN/PERSON_ONLY/UNMARKED_MUTATION message text, so e12ebf8's message changes broke nothing here.
  timestamp: 2026-12-09T22:37:04.074077+00:00
- actor: claude-code
  id: 01m9ef83e4mg8w40y87saqpmtj
  text: |-
    ### implement — changed
    - evidence: 3 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift, Tests/FoundationModelsCodeContextTests/Support/StopSpyOperating.swift; Package.resolved (root + IntegrationTests, gitignored) Extras 2dc506a -> d694dea, FolderWatch 7239247 kept. `/tmp/sah-build swift test`: 1373 tests in 118 suites passed, 0 failures; `swift test --package-path IntegrationTests`: 25 tests in 18 suites passed; the only warning in each is the allowed mlx-swift_Cmlx "missing creator".
    - next: /review; then commit, merge to main, send the id to the coordinator, foundationmodelsacpagent-76 and Extras (last subtask).
  timestamp: 2026-12-09T22:37:07.908343+00:00
- actor: claude-code
  id: 01m9eff88an23etsr2kpmnvvnk
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1373/118 passed, 0 failed, 0 skipped; IntegrationTests (venv on PATH) 25/18 passed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift clean; only the allowed mlx warning
    - next: commit, review
  timestamp: 2026-12-09T22:41:02.218332+00:00
- actor: claude-code
  id: 01m9efjh9f03m1z1mt3gy6ffd1
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (53fe8ce): 1 finding (1 confirmed, 1 refuted, 7 attempted, 0 failed) — Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift:196 reuse/reuse. Driver checks of the asks: execute and subscribe both return `denial.responseJSON()` for any non-nil `GraphQLGate.check` result and reach `api.respond` / `api.subscribe` only on nil, so no code is passed on to the engine; the table tests assert `spy.calls.value == 0` through execute and subscribe for unparsed, wrongFieldName and unknownCaller; the three folded unknown-caller tests were not weakened (stops == 0 became calls == 0, the code check stays through execute, subscribe now asserts byte equality with the gate's own denial).
    - next: implementer extracts one subscribe-stream helper used by both `firstSubscribeResponse` and `theStreamOfADenialEndsAfterOneResponse`; then re-review.
  timestamp: 2026-12-09T22:42:49.775629+00:00
- actor: claude-code
  id: 01m9efjzf8eq63j2955wam4zhz
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 3 files (gate gets nameHints; denial tests with a resolver-call count)
    - test: green — swift test 1373/118, 0 skipped; IntegrationTests 25/18, 0 skipped; lint clean
    - commit: 53fe8ce (branch gate-final)
    - review: findings — Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift:196 (subscribe call duplicated)
  timestamp: 2026-12-09T22:43:04.296964+00:00
- actor: claude-code
  id: 01m9efp9sd0ztak6w1mz6qagwh
  text: |-
    ### implement — changed
    - evidence: 1 file — Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift: new private helper `subscribeStream(of:on:)` holds the only `graph.subscribe(...)` call in the file; `firstSubscribeResponse` and `theStreamOfADenialEndsAfterOneResponse` both use it. Finding :196 reuse/reuse flipped to [x]. `/tmp/sah-build swift test --filter CodeContextGraphGate`: 8 tests in 1 suite passed; `/tmp/sah-build swift test`: 1373 tests in 118 suites passed, 0 failures; only the allowed mlx-swift_Cmlx "missing creator" warning; `swift format lint -s -r Tests` clean.
    - next: /review (re-review of the finding), then the last subtask (merge to main, send the id).
  timestamp: 2026-12-09T22:44:53.165096+00:00
- actor: claude-code
  id: 01m9efpjghhq5pvehpgnn16x9t
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1373/118 passed, 0 failed (implement step's full run on this tree); swift format lint clean. IntegrationTests not re-run: one unit-test file changed, which that package does not compile; 25/25 with 0 skipped on 53fe8ce with the same Sources.
    - next: commit, review HEAD~1..HEAD
  timestamp: 2026-12-09T22:45:02.097195+00:00
- actor: claude-code
  id: 01m9efrc5hyh5pzfr4qkzhnk8z
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (242398c) — 0 findings, 0 confirmed, 0 refuted, 7 attempted, 0 failed; 1 source file reviewed (CodeContextGraphGateTests.swift), 2 .kanban files ignored. The prior finding (CodeContextGraphGateTests.swift:196 reuse/reuse) is resolved: `theStreamOfADenialEndsAfterOneResponse` and `firstSubscribeResponse` both get their stream from `subscribeStream(of:on:)`, the only place that calls `graph.subscribe`.
    - next: orchestrator — full run, merge to main, send the id to the coordinator, foundationmodelsacpagent-76 and Extras (the last subtask).
  timestamp: 2026-12-09T22:46:01.137413+00:00
- actor: claude-code
  id: 01m9efrp888z3dkzj7c5hkzqyy
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — CodeContextGraphGateTests.swift (one subscribe helper)
    - test: green — swift test 1373/118; lint clean; IntegrationTests not re-run (test-only; 25/25 on 53fe8ce)
    - commit: 242398c (branch gate-final)
    - review: clean — 0 findings; prior :196 resolved
    - merge: to main now.
  timestamp: 2026-12-09T22:46:11.464751+00:00
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: done
position_ordinal: ffab80
title: 'Move to Extras main d694dea: the gate''s denial is final at the direct doors for every code (GATE_CANNOT_CHECK, parse, validation)'
---
Coordinator, /tmp/sah-shared/direct-endpoint-gate.md point 4 (added 2026-12-09 22:15), and Extras (8368128: fails closed with GATE_CANNOT_CHECK; d694dea: the gate gives the endpoint's own codes for a parse and a validation failure).

Our doors (CodeContextGraph.execute / subscribe, since ^tw8zb5y afe1557) return `denial.responseJSON()` for any denial and only call the engine when `GraphQLGate.check` returns nil. On Extras 2dc506a the gate returned nil for a document it could not parse, so such a document reached the engine (which then failed to parse it). With d694dea the gate itself denies it.

- [x] `swift package update FoundationModelsExtras` (root and IntegrationTests) only, to main d694dea or newer. Read Extras' changes since 2dc506a for anything else that breaks us.
- [x] Confirm no door passes a denied document on to the engine for ANY code (UNKNOWN_CALLER, CHILD_RUN, PERSON_ONLY, UNMARKED_MUTATION, GATE_CANNOT_CHECK, GRAPHQL_PARSE_FAILED, GRAPHQL_VALIDATION_FAILED).
- [x] Tests: a document the gate denies reaches no resolver (a count of resolver calls is 0) — at least for a parse failure, a validation failure (wrong field name) and UNKNOWN_CALLER, through `execute`; and `subscribe` returns the denial for them. Existing tests that expected the engine's own error for a bad document now see the gate's response: adapt them to the gate's codes and `extensions.correction`.
- [ ] Full run, review, merge to main, send the id to the coordinator, foundationmodelsacpagent-76 and Extras. #cross-repo

## Review Findings (2026-12-09 16:41)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 3 file(s) reviewed, 4 not reviewed.

> 4 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 4 file(s)

- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift:196` `reuse/reuse` — The test `theStreamOfADenialEndsAfterOneResponse` re-inlines the `graph.subscribe(query:variables:operationName:viewer:)` call that the helper `firstSubscribeResponse` already makes with the same arguments. Two copies of the same call setup in one file will drift apart if the subscribe signature or the denied-document arguments change, and only one of them gets fixed. Have `theStreamOfADenialEndsAfterOneResponse` obtain its stream from a shared helper (e.g. extract `subscribeStream(of:on:)` from `firstSubscribeResponse` and call it from both), so the subscribe call lives in one place.
