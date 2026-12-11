---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9jkdt46mef1fc5sg3rp4pj9
  text: |-
    Picked up. Research:
    - `swift package resolve FoundationModelsExtras --revision 2c23d200...` is rejected (dependents require branch main: "two different revision-based requirements"). Pinned with a one-line revision edit in both Package.resolved files, then `swift package resolve`. Extras Package.swift is unchanged from 076bc6ae, so no other pin moves.
    - Only break that reaches this package: `executableSchema`. No use of `argumentsJSON`, `GraphQLRootFields.select`, and no switch over `GraphQLDocumentRefusal`.
    - Every default of this schema is Int/Boolean/Float/enum, which the SDL gate also trusts. So the default-passes test cannot be red for this schema today; the `executableSchema` identity test is the red one.
    - Extras origin/main is already 6af8370, past the pin the card names.
  timestamp: 2026-12-11T13:07:07.014699+00:00
- actor: claude-code
  id: 01m9jknrtvsbh69r16dcnm180s
  text: |-
    ### implement — changed
    - evidence: 4 files — Package.resolved, IntegrationTests/Package.resolved (only the Extras revision), Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift (`executableSchema`; `gateSchema` now wraps `api.schema.schema`, no more `buildSchema` from SDL), Tests/FoundationModelsCodeContextTests/CodeContextGraphGateTests.swift. `swift build` clean; `swift test` 1440 passed; `swift test --package-path IntegrationTests` 25 passed, 3 skipped with "pylsp not found on $PATH" (pylsp is not installed on this machine; the Extras range changes only Sources/.../GraphQL/). Only warning: the one CLAUDE.md allows.
    - public API: added `CodeContextGraph.executableSchema: GraphQLSchema?`. Nothing removed or re-signed.
    - next: /review. Not committed.
  timestamp: 2026-12-11T13:11:27.835005+00:00
- actor: claude-code
  id: 01m9jm1skve3rgpsve1ag4grte
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (commit bb69ecc): findings 0, confirmed 0, refuted 1, attempted 7, failed 0. No file:line findings. 2 files reviewed; not reviewed: Package.resolved, IntegrationTests/Package.resolved (no validator matches), 2 .kanban/ files (.reviewignore).
    - next: moved to done. Board changes are not committed or pushed.
  timestamp: 2026-12-11T13:18:01.851253+00:00
- actor: claude-code
  id: 01m9jm1zxcmeer1d71gfy2cmah
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — Extras pin 2c23d200, executableSchema gate, tests
    - test: green — 1440 unit, 25 integration with pylsp (0 skipped; the implement run's 3 skips were a missing PATH), lint clean, both examples
    - commit: bb69ecc
    - review: clean — 0 findings; card is done
  timestamp: 2026-12-11T13:18:08.300872+00:00
position_column: done
position_ordinal: ffc380
title: 'Security: pin Extras 2c23d200 (repeated-operation crash, gate bypasses) and fix the breaks'
---
From the coordinator (swissarmyhammer-4e, 2026-12-11). Extras main 2c23d2006987e871c00cb588a2efa89b07745b4a refuses at the door a GraphQL document with the same operation written several times (it SIGTRAPped GraphQL 4.4.0's validate; a model's text can send it) and duplicate operation or fragment names. It also brings the gate step of c4841c74: /tmp/sah-shared/extras-gate-fix-c4841c7.md.

## What
- Pin Extras 2c23d200 in Package.resolved and IntegrationTests/Package.resolved. Move no other package unless the new Extras requires it (then say which and why). Never a plain `swift package update`.
- Breaks: `GraphQLFieldWork.argumentsJSON` is now `fieldArgumentsJSON` + `rootArgumentsJSON`; `GraphQLDocumentRefusal` has three new public cases; `GraphQLEndpoint.executableSchema` (default nil) — a gate built from SDL alone refuses some calls whose defaults SDL cannot express. This package builds its gate schema from SDL (GraphQL/CodeContextGraph.swift, `gateSchema`), so give `executableSchema` and build the gate the way Extras now says.

## Acceptance Criteria
- [x] Pins moved; build, unit and integration tests pass.
- [x] A document with one operation written several times is refused at each public door of the endpoint, with no resolver called and no crash.
- [x] Duplicate operation names and duplicate fragment names are refused the same way.
- [x] The endpoint gives its `executableSchema`; a call that relies on a schema default passes the gate.

## Tests
- [x] A test for each criterion. #cross-repo #security