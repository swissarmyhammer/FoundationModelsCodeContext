---
assignees:
- claude-code
depends_on:
- 01M9EGCMGZJKGDET0HHY95CQQ7
position_column: todo
position_ordinal: 8b80
title: 'Extras numbers-required (2ba803a): GraphQLGateSchema `schema:`, `personNoticeSink:`, GraphQLEndpoint `nameHints`'
---
Split from ^y95cqq7 (2026-12-09): Extras branch `numbers-required` (2ba803a) is not on Extras main yet; ^y95cqq7 merges the safety-required part (Extras main 9969799) now.

- [ ] `GraphQLGate.check` requires `schema: GraphQLGateSchema`: build `GraphQLGateSchema(endpoint: self)` ONE time in CodeContextGraph.init and pass it at the doors' gate call (GraphQL/CodeContextGraph.swift) and in the tests' gate calls (CodeContextGraphFieldMarksTests, CodeContextGraphGateTests).
- [ ] Required `personNoticeSink:` on `MountSite` and on `ToolContext`'s public init: Tests/FoundationModelsCodeContextTests/Support/RunContexts.swift (modelRun, childRun) pass a test sink.
- [ ] `GraphQLEndpoint` requires `nameHints: [String: String]` with no default: CodeContextGraph exposes its hints (CodeContextGraph.nameHints exists as a static).
- [ ] `OperationTool` lost `retryCap:` (no use here; check).
- [ ] When Extras main has it: build on it, full run, review, merge, ids to Extras and the coordinator. #cross-repo