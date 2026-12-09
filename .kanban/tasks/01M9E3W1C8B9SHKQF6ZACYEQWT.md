---
assignees:
- claude-code
depends_on:
- 01M9DY2638KT228P9D32CC51AQ
position_column: todo
position_ordinal: 8b80
title: Rename the code graph's `Diagnostic` / `DiagnosticSeverity` to `CodeDiagnostic` / `CodeDiagnosticSeverity` (composition clash with Agents)
---
Reported by ACPAgent (foundationmodelsacpagent-76, 2026-12-09): with the public `code` group in a session's `sah`, the composed schema fails: "GRAPHQL_COMPOSITION_FAILED: The GraphQL catalog groups agents and code give two different definitions of the type DiagnosticSeverity." Agents (foundationmodelsagents-8f) agreed: CodeContext renames; Agents keeps `Diagnostic` / `DiagnosticSeverity` (catalog-load findings, ERROR/WARNING/ADVISORY, shared by its agents and schedules groups). Ours are language-server diagnostics on a range, so no shared type.

- [ ] Rename the GraphQL type `Diagnostic` → `CodeDiagnostic` and the enum `DiagnosticSeverity` → `CodeDiagnosticSeverity` in the codeContext schema (GraphQL/CodeContextGraphSchema.swift and resolvers), the golden Goldens/codeContext.graphql, tests, skill texts under Documentation/skills, and docs. This is a deliberate rename (a break for documents that name the type), agreed by Agents and asked by ACPAgent.
- [ ] Check every other type name of the `code` group against the groups ACPAgent composes (read their goldens/fixtures, e.g. FoundationModelsAgents Tests/Fixtures/*.graphql, Multitool, Kanban, Marketplaces, Skills, Rules): list each further clash (same name, different definition) and rename it the same way (`Code` prefix), so the composition does not fail on the next one.
- [ ] Full run (unit + IntegrationTests + lint), review, merge to main, send the id to foundationmodelsacpagent-76, foundationmodelsagents-8f and the coordinator. Rebase `code-tool` after. #cross-repo