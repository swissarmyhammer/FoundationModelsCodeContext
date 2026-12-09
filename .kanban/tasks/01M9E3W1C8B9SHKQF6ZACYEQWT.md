---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9e4kex51323pkpjy3421b68
  text: |-
    Research (implement, picked up on branch code-diagnostic from main 9ab0a4c).

    Composition rule (Multitool origin/main GraphQLComposition/GroupTypeMerge.swift): two definitions of one name merge when their "shape" is equal — kind, name, directives, and fields/args/values/interfaces/members sorted by name, types and default values; descriptions are NOT compared. Different shape -> typeClash (GRAPHQL_COMPOSITION_FAILED). Each group's `<Group>Query`/`<Group>Mutation` name and the root names Query/Mutation/Subscription are reserved.

    Compared every non-root named type of our golden (32: DateTime, JSON, SymbolKind, Hover, Location, Symbol, File, SymbolPage, LocationPage, Position, CallEdge, CodeContextChange, DiagnosticSeverity, Diagnostic, FileEdit, CodeAction, CodeMatch, CodeMatchPage, GrepMatch, GrepMatchPage, Duplicate, DuplicatePage, AstMatch, AstMatchPage, BlastRadiusFile, BlastRadius, LanguageServerState, LanguageServer, Project, IndexStatus, RebuildLayer, RebuildIndexInput) against origin/main of: Agents agents.graphql + schedules.graphql; Kanban kanban.graphql; Marketplaces marketplaces.graphql; Rules rules.graphql; Skills skills.graphql; ACPAgent models.graphql + settings.graphql; Multitool environment/files/git/mcpServers/sessions/snapshots.graphql; TestudoApp filesView/spotlight.graphql (extra, not composed by ACPAgent). Script = graphql-core reimplementation of GroupTypeMerge.shape.

    Shared names:
    - DateTime (scalar): identical in agents, files, git, kanban, marketplaces, mcpServers, models, rules, schedules, sessions, settings, skills, snapshots, spotlight -> merges, keep (Extras standard scalar).
    - JSON (scalar): identical in the same groups minus spotlight -> merges, keep.
    - DiagnosticSeverity (enum): DIFFERENT in agents, schedules, marketplaces, mcpServers, models, rules, skills -> rename CodeDiagnosticSeverity.
    - Diagnostic (type): DIFFERENT in agents, schedules, marketplaces, mcpServers, models, rules, skills -> rename CodeDiagnostic.
    - File (type): DIFFERENT from Multitool `files` group's File (id/name/kind/size/text...) -> rename CodeFile (the next clash the card asks to catch).
    No other name is shared; no type of ours ends in Query/Mutation. New names CodeFile/CodeDiagnostic/CodeDiagnosticSeverity appear in no other SDL.

    Places that carry the GraphQL names: Type/Enum `as:` names in GraphQL/CodeContextGraph.swift (File) and CodeContextGraphEditSchema.swift; field-mark key "File.diagnostics" in CodeContextGraph+Group.swift contentFieldOperations (keyed by GraphQL type name -> "CodeFile.diagnostics") and its test CodeContextGraphFieldMarksTests; doc comments in GraphQL/*.swift and tests; Documentation/skills/code-analyzing/SKILL.md ("A `File` has..."). Swift types (LSP Diagnostic/DiagnosticSeverity, CodeContextGraphFile...) stay. README/ARCHITECTURE/docs name none of the three types.
  timestamp: 2026-12-09T19:31:05.765230+00:00
- actor: claude-code
  id: 01m9e5qs9ckjemj2mzmzds2agk
  text: |-
    Implementation landed (uncommitted, branch code-diagnostic).

    Shared names of the `code` group with the groups ACPAgent composes (origin/main fixtures/goldens of Agents agents+schedules, Kanban, Marketplaces, Rules, Skills, ACPAgent models+settings, Multitool environment/files/git/mcpServers/sessions/snapshots; TestudoApp filesView/spotlight also checked), compared with Multitool's GroupTypeMerge shape rule (descriptions ignored):
    | name | shared with | verdict | action |
    |---|---|---|---|
    | DateTime (scalar) | agents, files, git, kanban, marketplaces, mcpServers, models, rules, schedules, sessions, settings, skills, snapshots, spotlight | identical | keep (merges) |
    | JSON (scalar) | agents, files, git, kanban, marketplaces, mcpServers, models, rules, schedules, sessions, settings, skills, snapshots | identical | keep (merges) |
    | DiagnosticSeverity (enum) | agents, schedules, marketplaces, mcpServers, models, rules, skills | different | renamed CodeDiagnosticSeverity |
    | Diagnostic (type) | agents, schedules, marketplaces, mcpServers, models, rules, skills | different | renamed CodeDiagnostic |
    | File (type) | Multitool `files` group | different (id/name/kind/size/...) | renamed CodeFile |
    Every other of our 32 named types is in no other group; none collides with a reserved `<Group>Query`/`<Group>Mutation` name; the new names are in no other SDL. Page types are per item (SymbolPage, LocationPage, CodeMatchPage, ...) so none is shared.

    Changes: Graphiti `as:` names (CodeContextGraph.swift File->CodeFile; CodeContextGraphEditSchema.swift Diagnostic/DiagnosticSeverity); field-mark key `File.diagnostics` -> `CodeFile.diagnostics` in CodeContextGraph+Group.swift contentFieldOperations (it is keyed by the GraphQL type name, so a missed rename would drop the mark); golden codeContext.graphql (only these three names: 15 lines); CodeContextGraphFieldMarksTests key; doc comments naming the GraphQL types in GraphQL/*.swift and tests; Documentation/skills/code-analyzing/SKILL.md. Swift types (LSP `Diagnostic`/`DiagnosticSeverity`, `CodeContextGraphFile`, `CodeContextGraphDiagnostic*`) unchanged. README/ARCHITECTURE/docs name none of these GraphQL types, so no change there.

    TDD: RED = golden test + theContentFieldHasItsReadOperation("CodeFile.diagnostics") failed; GREEN after the source change.

    Remaining from subtask 3 (outside this implement step, not done): review, merge to main, send the id to foundationmodelsacpagent-76, foundationmodelsagents-8f and the coordinator, rebase `code-tool`. Note for code-tool rebase: any new GraphQL text there naming `File`/`Diagnostic` must use the new names.
  timestamp: 2026-12-09T19:50:56.044521+00:00
- actor: claude-code
  id: 01m9e5qy0azqw57hqqzq2tdhy5
  text: |-
    ### implement — changed
    - evidence: 12 files — Sources/FoundationModelsCodeContext/GraphQL/{CodeContextGraph.swift, CodeContextGraph+Group.swift, CodeContextGraphEditSchema.swift, CodeContextGraphEditTypes.swift, CodeContextGraphResolver+Edits.swift, CodeContextGraphResolver+Nodes.swift, CodeContextGraphSchema.swift}, Tests/FoundationModelsCodeContextTests/{Goldens/codeContext.graphql, CodeContextGraphFieldMarksTests.swift, CodeContextGraphEditTests.swift, CodeContextGraphNodeTests.swift}, Documentation/skills/code-analyzing/SKILL.md. `swift format lint --strict` exit 0; `/tmp/sah-build swift test` 1365 tests / 117 suites passed; `/tmp/sah-build swift test --package-path IntegrationTests` 23 tests / 16 suites passed, 3 skipped (pylsp not found on $PATH, environment, unrelated); only the allowed mlx-swift_Cmlx "missing creator" warning.
    - next: /test, /review, then commit + merge to main and notify foundationmodelsacpagent-76, foundationmodelsagents-8f and the coordinator; rebase code-tool.
  timestamp: 2026-12-09T19:51:00.874490+00:00
- actor: claude-code
  id: 01m9e66jhqrwyek5cv0mq2yrvc
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1365 tests in 117 suites passed; swift test --package-path IntegrationTests (pylsp on PATH) — 23 tests in 16 suites passed, 0 skipped; swift format lint -s -r Sources Tests IntegrationTests Package.swift clean; only warning is the CLAUDE.md allowed mlx missing creator
    - next: review/commit
  timestamp: 2026-12-09T19:59:00.663371+00:00
- actor: claude-code
  id: 01m9e6arp2jm8a57b1frnwz5ke
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (98d4095) — counts findings 0, confirmed 0, refuted 0, attempted 7, failed 0; 10 files in the diff with validators run; .kanban/ ignored; SKILL.md and Goldens/codeContext.graphql had no matching validator (golden renames CodeDiagnostic/CodeDiagnosticSeverity/File rename agreed with Agents and ACPAgent)
    - next: orchestrator merges to main, sends the id to foundationmodelsacpagent-76, foundationmodelsagents-8f and the coordinator, then rebases code-tool
  timestamp: 2026-12-09T20:01:18.018358+00:00
- actor: claude-code
  id: 01m9e6b37r7702p8vegxjp2gzq
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — 12 files; renames Diagnostic→CodeDiagnostic, DiagnosticSeverity→CodeDiagnosticSeverity, File→CodeFile (32 type names checked against every composed group; DateTime and JSON shared and identical)
    - test: green — swift test 1365/117; IntegrationTests 23/16, 0 skipped; lint clean
    - commit: 98d4095 (branch code-diagnostic)
    - review: clean — 0 findings
    - merge: to main now.
  timestamp: 2026-12-09T20:01:28.824219+00:00
depends_on:
- 01M9DY2638KT228P9D32CC51AQ
position_column: done
position_ordinal: ffa880
title: Rename the code graph's `Diagnostic` / `DiagnosticSeverity` to `CodeDiagnostic` / `CodeDiagnosticSeverity` (composition clash with Agents)
---
Reported by ACPAgent (foundationmodelsacpagent-76, 2026-12-09): with the public `code` group in a session's `sah`, the composed schema fails: "GRAPHQL_COMPOSITION_FAILED: The GraphQL catalog groups agents and code give two different definitions of the type DiagnosticSeverity." Agents (foundationmodelsagents-8f) agreed: CodeContext renames; Agents keeps `Diagnostic` / `DiagnosticSeverity` (catalog-load findings, ERROR/WARNING/ADVISORY, shared by its agents and schedules groups). Ours are language-server diagnostics on a range, so no shared type.

- [x] Rename the GraphQL type `Diagnostic` → `CodeDiagnostic` and the enum `DiagnosticSeverity` → `CodeDiagnosticSeverity` in the codeContext schema (GraphQL/CodeContextGraphSchema.swift and resolvers), the golden Goldens/codeContext.graphql, tests, skill texts under Documentation/skills, and docs. This is a deliberate rename (a break for documents that name the type), agreed by Agents and asked by ACPAgent.
- [x] Check every other type name of the `code` group against the groups ACPAgent composes (read their goldens/fixtures, e.g. FoundationModelsAgents Tests/Fixtures/*.graphql, Multitool, Kanban, Marketplaces, Skills, Rules): list each further clash (same name, different definition) and rename it the same way (`Code` prefix), so the composition does not fail on the next one.
- [ ] Full run (unit + IntegrationTests + lint), review, merge to main, send the id to foundationmodelsacpagent-76, foundationmodelsagents-8f and the coordinator. Rebase `code-tool` after. #cross-repo