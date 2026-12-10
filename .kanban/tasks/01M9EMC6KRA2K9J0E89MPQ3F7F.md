---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9en4frqcy2a76zeha80arv3
  text: |-
    Research: every nested (non-root) field checked against its resolver.
    Runs an operation (the main engine call):
    - get hover: Symbol.hover, Position.hover
    - get definition: Symbol.definition, Position.definition
    - get type_definition: Symbol.typeDefinition, Position.typeDefinition
    - get references: Symbol.references, Position.references
    - get implementations: Symbol.implementations, Position.implementations
    - get inbound_calls: Position.callers (then list symbols to map callers to outline symbols)
    - get callgraph: Symbol.callers, Symbol.callees (already marked by ^ctjzsdm)
    - list symbols: CodeFile.symbols (outline), Position.symbol and the `symbol` edge of each place (Location, CodeMatch, GrepMatch, AstMatch, CodeDiagnostic, FileEdit) via narrowestSymbol -> operating.listSymbols
    - detect projects: LanguageServer.projects (DetectProjectsOperation.run)
    - get lsp_status: Project.languageServer (GetLspStatusOperation.run)
    - already marked: Symbol.source (get symbol), CodeFile.diagnostics, Position.codeActions, Position.renameEdits
    Runs no operation: every `file` edge (constructs CodeFile), CallEdge.symbol/location (stored), BlastRadiusFile.symbol (stored), BlastRadius.files/symbols, Duplicate.a/b, CodeAction.edits, Hover.text, scalars. enginePosition/resolvePosition and isIndexed are no operation.
    All these operations state exposure .graphQL or .both; exposure is not changed. Marks are single main op per field, as ^ctjzsdm did.
  timestamp: 2026-12-10T00:20:00.919073+00:00
- actor: claude-code
  id: 01m9enfyn2jby21yr8y988kraq
  text: |-
    Implementation landed. Correction to the research note: the outline operation's op string is `list symbol` (ListSymbolOperation, noun "symbol"), not `list symbols`.
    - GraphQL/CodeContextGraph+Group.swift: `callGraphFieldOperations` generalized to `navigationFieldOperations` (Symbol/Position hover, definition, typeDefinition, references, implementations from one shared table x the two types; Symbol.callers/callees `get callgraph`; Position.callers `get inbound_calls`), plus `outlineFields` (`list symbol`: CodeFile.symbols, Position.symbol and the `symbol` edge of Location, CodeMatch, GrepMatch, AstMatch, CodeDiagnostic, FileEdit) and `managementFieldOperations` (LanguageServer.projects `detect projects`, Project.languageServer `get lsp_status`). `nestedFieldOperations` merges all four tables. One main operation per field, as ^ctjzsdm did (the call edges also read outlines; that is stated in the doc). No exposure changed; marks only read the existing field views.
    - Tests: CodeContextGraphFieldMarksTests gets `nestedFields` (27 coordinates -> op) with a parameterized test, `operationlessNestedFields` (17 `file`/stored-object edges) asserting no mark, and a test that the marked nested coordinates are exactly `nestedFields`. RED: 21 missing marks + set mismatch; GREEN: 13 tests in the suite pass.
    - Full suite: 1380 tests, 1 failure unrelated to this change: CodeContextE2ETests.isReadyIsFalseWhileAnAutoInstallIsPendingAndTrueOnceItResolves (isReady / finalState after the auto-install wait, 18.3 s, load average ~92); it passed alone in 0.04 s. Filed as ^7bc372z. Golden SDL test passes (unchanged). `swift format lint -s -r Sources Tests`: clean. Build: only the allowed mlx missing-creator warning.
    - The Extras checkout here (d694dea) does not contain `unfieldedOperationProblems` (d40bd70), so that check was not run against code_navigation in this step.
  timestamp: 2026-12-10T00:26:16.610961+00:00
- actor: claude-code
  id: 01m9eng0r6ffs91kf1n3npp1jw
  text: |-
    ### implement — changed
    - evidence: 2 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift, Tests/FoundationModelsCodeContextTests/CodeContextGraphFieldMarksTests.swift. `/tmp/sah-build swift test --filter CodeContextGraphFieldMarksTests`: 13 tests pass. Full `swift test`: 1380 tests, 1 unrelated load flake (CodeContextE2ETests.isReadyIsFalseWhileAnAutoInstallIsPendingAndTrueOnceItResolves, passes alone; ^7bc372z). swift format lint clean.
    - next: /test, then /review
  timestamp: 2026-12-10T00:26:18.758642+00:00
- actor: claude-code
  id: 01m9enmwnrkahz1qrp5j9atmg7
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1380 tests in 119 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests (venv PATH) — 25 tests in 18 suites passed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift — clean. Only warning in either build: the allowed mlx "missing creator" one. isReadyIsFalseWhile... passed (8.193 s under load ~50); noted on ^7bc372z, left open.
    - next: review/commit
  timestamp: 2026-12-10T00:28:58.424588+00:00
- actor: claude-code
  id: 01m9enr96qcfqhj79n0xn05h80
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (972cb6d) — 0 findings, 0 confirmed, 0 refuted (7 attempted, 0 failed); 2 Swift files reviewed, 6 .kanban files excluded by .reviewignore. Checked each mark against its resolver: Symbol/Position hover, definition, typeDefinition, references and implementations go through hoverText/definitionLocations/typeDefinitionLocations/referencePage/implementationPage, which call operating.hover/definition/typeDefinition/references/implementations. Position.callers goes through inboundCallEdges, which calls operating.inboundCalls. CodeFile.symbols goes through outline. Position.symbol and the symbol edge of every CodeContextGraphPlace conformer (Location, CodeMatch, GrepMatch, AstMatch, CodeDiagnostic, FileEdit) go through narrowestSymbol. Both outline and narrowestSymbol call operating.listSymbols. LanguageServer.projects runs DetectProjectsOperation through detectedProjects. Project.languageServer runs GetLspStatusOperation through languageServer(ofLanguage:). The fields that stay unmarked (the file edges, CallEdge.symbol/location, BlastRadius*, Duplicate.a/b, CodeAction.edits) only return objects that already exist. nestedFieldOperations feeds only nestedMarks/fieldMarks. No exposure, schema or golden changed.
    - next: none — task done
  timestamp: 2026-12-10T00:30:49.559394+00:00
- actor: claude-code
  id: 01m9enrm57nrvdnexsht1ntyt5
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — 21 nested fields get their operation's read mark; tables in CodeContextGraph+Group.swift; tests over 27 marked / 17 unmarked fields
    - test: green — swift test 1380/119, 0 skipped; IntegrationTests 25/18, 0 skipped; lint clean
    - commit: 972cb6d (branch nested-marks)
    - review: clean — 0 findings
    - merge: to main now.
  timestamp: 2026-12-10T00:31:00.775475+00:00
position_column: done
position_ordinal: ffb080
title: 'Field marks: nested navigation fields that run `code_navigation` ops (`get inbound_calls`, `get references`, `get implementations`, `get type_definition`) have no mark'
---
Found while working ^ctjzsdm. `Position.callers` runs `get inbound_calls`; `Symbol`/`Position` `references`, `implementations` and `typeDefinition` run `get references`, `get implementations` and `get type_definition`. Each of those operations states `exposure: .graphQL`, yet no stated mark (`CodeContextGraph.markOperations`, `contentFieldOperations`, `callGraphFieldOperations` in GraphQL/CodeContextGraph+Group.swift) names them. The Extras d40bd70 check (`GraphQLCatalogGroupCheck.unfieldedOperationProblems`) only runs today with the first group-providing tool (`code_search`), so it does not flag them; a check with `code_navigation` would report each as "no field of the group code runs it".

- [x] Confirm each field and the operation its resolver calls (GraphQL/CodeContextGraphResolver+Navigation.swift).
- [x] Give each such field a stated mark with its operation (same mechanism as `nestedFieldOperations`), with a test in CodeContextGraphFieldMarksTests; keep the golden unchanged.
#cross-repo