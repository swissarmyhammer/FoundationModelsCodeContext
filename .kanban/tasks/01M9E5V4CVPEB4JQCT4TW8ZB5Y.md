---
assignees:
- claude-code
depends_on:
- 01M9E3W1C8B9SHKQF6ZACYEQWT
position_column: todo
position_ordinal: 8b80
title: Extras `GraphQLGate.check` requires `refusesUnknownCaller:` — update CodeContextGraphFieldMarksTests
---
Asked by Extras (foundationmodelsextras-4c, 2026-12-09). Extras branch `gate-required` 5d8fb7e makes `refusesUnknownCaller: Bool` a REQUIRED argument of `GraphQLGate.check`; it lands on Extras main right after the dotfolder watch. Until then the argument does not exist on Extras main, so this cannot merge before Extras does.

- [ ] When Extras main has it: Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift:93 (check the line) — add `refusesUnknownCaller: false`; search Sources, Tests and IntegrationTests for every other `GraphQLGate.check` call and decide the right value for each (Extras gives `false` for this test line).
- [ ] `swift package update FoundationModelsExtras` only (FolderWatch stays pinned unless moved by its own card); full run, review, merge, send the id to Extras and the coordinator. #cross-repo