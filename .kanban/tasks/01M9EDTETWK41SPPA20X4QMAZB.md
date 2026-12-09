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
depends_on:
- 01M9E7CGC8MRCNN2F844DN9TR9
position_column: doing
position_ordinal: '8580'
title: 'Move to Extras main d694dea: the gate''s denial is final at the direct doors for every code (GATE_CANNOT_CHECK, parse, validation)'
---
Coordinator, /tmp/sah-shared/direct-endpoint-gate.md point 4 (added 2026-12-09 22:15), and Extras (8368128: fails closed with GATE_CANNOT_CHECK; d694dea: the gate gives the endpoint's own codes for a parse and a validation failure).

Our doors (CodeContextGraph.execute / subscribe, since ^tw8zb5y afe1557) return `denial.responseJSON()` for any denial and only call the engine when `GraphQLGate.check` returns nil. On Extras 2dc506a the gate returned nil for a document it could not parse, so such a document reached the engine (which then failed to parse it). With d694dea the gate itself denies it.

- [x] `swift package update FoundationModelsExtras` (root and IntegrationTests) only, to main d694dea or newer. Read Extras' changes since 2dc506a for anything else that breaks us.
- [x] Confirm no door passes a denied document on to the engine for ANY code (UNKNOWN_CALLER, CHILD_RUN, PERSON_ONLY, UNMARKED_MUTATION, GATE_CANNOT_CHECK, GRAPHQL_PARSE_FAILED, GRAPHQL_VALIDATION_FAILED).
- [x] Tests: a document the gate denies reaches no resolver (a count of resolver calls is 0) — at least for a parse failure, a validation failure (wrong field name) and UNKNOWN_CALLER, through `execute`; and `subscribe` returns the denial for them. Existing tests that expected the engine's own error for a bad document now see the gate's response: adapt them to the gate's codes and `extensions.correction`.
- [ ] Full run, review, merge to main, send the id to the coordinator, foundationmodelsacpagent-76 and Extras. #cross-repo