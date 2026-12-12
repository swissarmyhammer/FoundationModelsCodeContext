---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9n4x4n6qqyaq7wcxt5k3c3j
  text: 'Coordinator 2026-12-12: use the read-only audit /tmp/sah-shared/audit/FoundationModelsCodeContext.md (17 findings, 14 unsure, ~954 lines). User''s test: a HARD-CODED worry about what a local in-process tool might be asked to do goes (field marks 257 lines, the gate feed, caller trust, "no content in a log record" 137 lines — user: "i''m ok with secrets in memory", redaction removed everywhere); a product rule or a thing a person configures stays (exclude patterns, index limits about size/speed). Decide the 14 unsure rows by that test; ask the coordinator about only one that cannot be decided. Do not wait for the Extras id for what is optional on the current pin. Closing review = reading review (no mcp__sah__review). Report lines removed and the main id. Starts after qyba2gf is done (shared tree).'
  timestamp: 2026-12-12T12:51:03.974025+00:00
- actor: claude-code
  id: 01m9n6q2rgsbw2gz4t7xyxfbmk
  text: 'Extras main 8a4acc7 (also f97faee, dbc711d) is pushed: the breaking removal. Pin 8a4acc7 and fix against it. REMOVED: GraphQLGate, GraphQLGateSchema, GraphQLFieldCheck, GraphQLFieldWork, GraphQLUnresolvedFieldWork, GraphQLFieldDenial (+codes), GraphQLRootKind/RootField/NestedField/RootFields, GraphQLFieldMark/FieldMarks/FieldOperation/InputSelection, derivedFieldMarks, GraphQLCatalogGroup.fieldMarks, GraphQLCatalogGroupConformance.modelChanges(of:), GraphQLEndpoint.executableSchema/.fieldMarks, SchemaOnlyGraphQLEndpoint.executableSchema/.fieldMarks and init params, GraphQLTool.init checks:/nameHints:, GraphQLDocumentRefusal slow-ceiling cases (kept: crash refusals, depth 30/value depth 10, cancelled), GraphQLViewer.Trust/.trust/trust:, requireMutationAccess(for:), GraphQLToolkitError.externalClientReadOnly, ChangeLogAudience, ChangeLogCursorSeal, PathConfinement, TemplateEngine.Trust and render(trust:), QuarantinedText/SpanBuilder, InMemorySessionDirectory.LoopGuards, ElicitationRequest.sensitive, OperationFact/AppParameterDeclaration/OperationArgumentNames and facts/appParameters/names members, macro args @Operation(facts:appParameters:) and @OperationParam(names:). NEW: a cancelled task ends a GraphQL call as CANCELLED. STAYS: OperationLookup, OperationRuleDenial, MountSite.admitting, UserPresence, ToolContext.parentSessionID, SandboxProbe, OperationMarkCheck, strict names. No shims.'
  timestamp: 2026-12-12T13:22:42.576049+00:00
- actor: claude-code
  id: 01m9n8qx6mmazna4814137anc5
  text: |-
    ### implement — changed
    - evidence: worktree FoundationModelsCodeContext-xfzynvm, branch xfzynvm, commit 6197f3a (from main 5dbb86b). 87 files changed, 492 insertions, 3463 deletions. Extras pinned to c503d03ba051492406f2de88b8c2415283e5db2f in Package.resolved and IntegrationTests/Package.resolved (Package.swift keeps branch: main). swift build and swift test green (1426 tests, only the mlx-swift_Cmlx 'missing creator' warning). Integration package: all pass (checked in a copy named FoundationModelsCodeContext, because the worktree directory name breaks the package identity of IntegrationTests; a worktree artifact, not a repo change).
    - REMOVED: gate at execute/subscribe, gateSchema, fieldChecks, unknown-caller and isChildRun inputs, viewer use (parameter stays, protocol), field marks (derivedFieldMarks, markOperationSets, mutationCallers, nested field tables), executableSchema (endpoint and schema parts), SchemaOnlyGraphQLEndpoint marks/executableSchema params, `facts:` on start/stop lsp and rebuild index, INVALID_PATH and isSafeRelativePath (sessionPath now only converts an absolute path in the folder to the row key), realpath guard of acceptsDocument, traversal re-checks in the two index workers, `.trusted` change log audience (cursor is now a property), the 'no content in telemetry' rule with SpanErrorType, InstallFailureReason and the persisted install reason (a span records the real error; a failed install logs the output tail under lsp.install.output), tests and docs of all of these (gate, field marks, logging content, telemetry content safety, path guards, run contexts).
    - KEPT (product rule or configured): exclude/ignore rules, hidden and hard-skip names, symlink skip of walks, auto-install switch, LSP frame limits, depth clamps, result caps, ServerRequestReply, overlappingRoot, rootKey, exposure of the three model operations, restart budgets, child process env, diagnostics scope row-key conversion (renamed rowKey; it is the key conversion, not a guard).
    - NEEDED beyond the card: the group `code` now states noun symbols and declaredExtraFields for `search code` and `detect projects`, because the Extras group check and toolGuidance now read the contract instead of marks. DOCUMENT_TOO_LARGE handling had no code of its own here; api.respond/subscribe call GraphQLDocumentDoor, covered by a new test (depth 40 gives DOCUMENT_TOO_LARGE).
    - next: /review
  timestamp: 2026-12-12T13:58:06.804660+00:00
position_column: doing
position_ordinal: '8180'
title: Remove the per-field gate and defenses against the tool's own caller
---
Coordinator (swissarmyhammer-4e) 2026-12-12, user's words: tools run IN PROCESS; no protection from rogue network calls; find and eliminate 'fake security' code. A rule sees a whole `sah` GraphQL call as ONE session lifecycle event; REMOVED in every package: the per-field gate, field marks, CodeContextGraph.executableSchema as far as it feeds the gate, DOCUMENT_TOO_LARGE handling, any refusal of an unknown caller.

WAITS for: Extras removes its gate API first and sends the names that disappear (an Extras main id). Fix against that id. Do not start before; do not run concurrently with qyba2gf (shared tree).

- [ ] Find on main what defends the `code` tool or the codeContext endpoint against its own caller (field marks, gate hints, schema-only/executableSchema feeding the gate, DOCUMENT_TOO_LARGE, caller refusals) and remove it.
- [ ] Pin the Extras id that removes the gate API; build and test green.
- [ ] Report to the coordinator: what was removed, line counts, main id. #tools