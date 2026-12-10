---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9g6ammnn002brxx7x1wka00
  text: |-
    Research (branch schema-only-group, Extras 7589cd8): what in the schema needed a live object.
    - SDL: Graphiti's `SchemaBuilder(CodeContextGraphResolver.self, CodeContextGraphContext.self)` needs the resolver TYPE only; Extras' `API.sdl` is `printSchema(schema: schema.schema)`. The resolver instance was only stored beside it. Factored into `CodeContextGraphAPI.makeSchema()` (private static) and `makeSDL()`; `init(resolver:)` calls `makeSchema()`.
    - Marks: `markTools(operating:)` built the three `OperationTool`s over a `CodeContextToolContext(operating:)` only to read `fieldOperationDescriptors`. Those are `OperationDescriptor.descriptors(of: operations, resolver: OperationResolver(verbAliases:nounAliases:))` filtered on `exposure.includesGraphQL` (Extras OperationTool init) — no context. New `CodeContextToolDefinition` protocol (Tools/CodeContextToolDefinition.swift) on the three tool enums gives that field view statically; `markTools(operating:)` is gone, `markTools` is the list of the three definitions; `CodeContextGraph.derivedFieldMarks()` derives the marks (same pattern as Kanban's `KanbanGraph.derivedFieldMarks()`: the derivation group gets sdl "" and a `preconditionFailure` endpoint, because `derivedFieldMarks(toolName:...)` reads only fields and feeds). `marks(of:tools:)` stays as a wrapper (a test calls it with a tool-only tool).
    - Group: `group(marks:)` now forwards to a static `group(marks:sdl:endpoint:)`; `scope`/`version` come from new statics `endpointScope`/`schemaVersion`. `fieldMarks` became `public let` (it was `private(set) var` only for the two-step init).
    - `CodeContextGraph.schemaParts()` (GraphQL/CodeContextGraphSchemaParts.swift) returns `CodeContextGraphSchemaParts { name, version, scope, schema, fieldMarks, nameHints }` + `group(endpoint:)` — exactly the parameters of the coming `SchemaOnlyGraphQLEndpoint(name:version:scope:schema:fieldMarks:nameHints:)`.
    - Live behaviour: the endpoint init no longer builds three tools (no schema fusion per endpoint); its marks are the same (test compares with marks of the real tools over a live context).
  timestamp: 2026-12-10T14:39:42.741467+00:00
- actor: claude-code
  id: 01m9g6ar22fcpgk96szy6n0x3c
  text: |-
    What remains for when Extras lands `SchemaOnlyGraphQLEndpoint` and its compare helper (this pass did only the part that needs neither):
    1. Add `public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup` to `CodeContextGraph` (GraphQL/CodeContextGraphSchemaParts.swift): `let parts = try schemaParts()`, then `parts.group { _ in SchemaOnlyGraphQLEndpoint(name: parts.name, version: parts.version, scope: parts.scope, schema: parts.schema, fieldMarks: parts.fieldMarks, nameHints: parts.nameHints) }` (build the endpoint once, outside the closure).
    2. Tests: in CodeContextGraphSchemaPartsTests, compare `schemaOnlyGroup()` with a live `catalogGroup` through Extras' compare helper (it replaces the hand-made `groupParts` table of `theGroupIsTheGroupOfTheEndpoint`); add a public-API test (plain import, like CodeContextGroupPublicAPITests) that `schemaOnlyGroup()` is reachable and that a call on its endpoint gets the coded refusal of Extras.
    3. ARCHITECTURE.md "The group `code`": name `schemaOnlyGroup()` beside `schemaParts()`.
    4. Then the card's last subtask: full run, review, merge to main, `>>` the main id to /tmp/sah-shared/schema-only-group.md, tell foundationmodelsacpagent-76 and the coordinator, rebase `code-tool` and `step5-old-tools`.
  timestamp: 2026-12-10T14:39:46.242874+00:00
- actor: claude-code
  id: 01m9g6b1sanenszyrmca6kkbzn
  text: |-
    ### implement — changed
    - evidence: 6 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift, Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift, Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphSchemaParts.swift (new), Sources/FoundationModelsCodeContext/Tools/CodeContextToolDefinition.swift (new), Tests/FoundationModelsCodeContextTests/CodeContextGraphSchemaPartsTests.swift (new, 7 tests / 19 cases), ARCHITECTURE.md. RED: the new suite did not compile ("type 'CodeContextGraph' has no member 'schemaParts'"); GREEN: 7 tests passed. `/tmp/sah-build swift test`: 1403 tests in 124 suites passed, only the allowed mlx "missing creator" warning; `swift format lint -s -r Sources Tests`: clean. Not committed.
    - scope: only the Extras-independent part (as instructed). Subtask 2 checked. Subtasks 1 and 3 are partial on purpose: `schemaOnlyGroup()` and the Extras compare helper wait for Extras' `SchemaOnlyGraphQLEndpoint` (see the previous comment for the exact remainder). Subtask 4 not started.
    - next: /review of this pass; then the remainder when Extras sends its id.
  timestamp: 2026-12-10T14:39:56.202370+00:00
- actor: claude-code
  id: 01m9g6xfv8p36913k2y1m9epp5
  text: |-
    Second pass (coordinator: Extras main 379c99a landed). Supersedes the "what remains" comment above, except its item 4.
    - Updated ONLY FoundationModelsExtras (7589cd8 → 379c99a) in Package.resolved and IntegrationTests/Package.resolved (both gitignored). The diff of each is the one Extras revision line; FolderWatch stays 7239247 and mlx-swift 6ba624b. No other Extras break: the unit build and `swift build --build-tests --package-path IntegrationTests` both compile clean.
    - Added `public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup` on `CodeContextGraph`, beside `catalogGroup` (GraphQL/CodeContextGraph+Group.swift). It is `schemaParts().group { _ in endpoint }`, and the endpoint is ONE `SchemaOnlyGraphQLEndpoint(name:version:scope:schema:fieldMarks:nameHints:)` built from the parts.
    - Tests (CodeContextGraphSchemaPartsTests): `theSchemaOnlyGroupIsTheGroupOfTheEndpoint` = `GraphQLSchemaOnlyGroupCheck.problems(schemaOnly:live:) == []` against a live graph's `catalogGroup`. `theSchemaOnlyEndpointRefusesACall` checks that the error codes are exactly [STORE_NOT_BOUND]. Kept from the first pass, because the check does not cover them: `thePartsNeedNoContext` (no fixture or temp dir, schema == golden SDL), `theMarksAreTheMarksOfTheTools` (static marks == marks of the three real OperationTools over a live context) and `theDescriptionIsTheDescriptionOfTheEndpoint` (name/version/scope). Removed my hand-made group-part table and the schema/marks/hints part tests, which the Extras check now covers. Added `theSchemaOnlyGroupIsPublic` to CodeContextGroupPublicAPITests (plain import).
    - RED: "type 'CodeContextGraph' has no member 'schemaOnlyGroup'". GREEN: 8 tests in 2 suites.
    - ARCHITECTURE.md "The group `code`" now names `schemaOnlyGroup()` and the check.
  timestamp: 2026-12-10T14:50:00.424370+00:00
- actor: claude-code
  id: 01m9g6xjvtxjs1vpmgthdmmfyy
  text: |-
    ### implement — changed
    - evidence: 7 files. Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph.swift, Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift, Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphSchemaParts.swift (new), Sources/FoundationModelsCodeContext/Tools/CodeContextToolDefinition.swift (new), Tests/FoundationModelsCodeContextTests/CodeContextGraphSchemaPartsTests.swift (new), Tests/FoundationModelsCodeContextTests/CodeContextGroupPublicAPITests.swift, ARCHITECTURE.md. Package.resolved and IntegrationTests/Package.resolved are gitignored; Extras moved to 379c99a and nothing else moved. `/tmp/sah-build swift test`: 1402 tests in 124 suites passed, and the only warning is the allowed mlx "missing creator" one. The IntegrationTests build is clean. `swift format lint -s -r Sources Tests` is clean. Not committed.
    - subtasks: 3/4. Subtask 4 (review, merge to main, `>>` the main id, notify, rebase `code-tool`/`step5-old-tools`) belongs to the later pipeline steps.
    - next: /review.
  timestamp: 2026-12-10T14:50:03.514417+00:00
- actor: claude-code
  id: 01m9g77kzjr2bnmerxymv6j0hh
  text: |-
    ### test — green
    - evidence: HEAD 00f2d28 + uncommitted ^wsvr4z2 changes; Extras 379c99a in both Package.resolved; no SWIFT_BACKTRACE. `/tmp/sah-build swift test` exit 0 — 1402 tests in 124 suites passed, 0 failed, 0 skipped, 0 issues. `swift test --package-path IntegrationTests` (venv on PATH) exit 0 — 25 tests in 18 suites passed, 0 failed, 0 skipped. `swift build` exit 0. `swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift` exit 0, no output. The only warning in all three swift runs is the allowed CLAUDE.md mlx-swift_Cmlx.bundle "missing creator" warning. No code changed by this step.
    - next: review
  timestamp: 2026-12-10T14:55:32.338156+00:00
- actor: claude-code
  id: 01m9g7c824d5w3awt0vbxr8nrq
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (5b80359) — 0 findings, 0 confirmed, 0 refuted; 7 validator runs attempted, 0 failed; 6 files reviewed; not reviewed: .kanban/ (ignore rule, 2 files), ARCHITECTURE.md (no validator matches)
    - next: orchestrator runs merge to main, appends the main id to /tmp/sah-shared/schema-only-group.md, notifies, rebases code-tool and step5-old-tools
  timestamp: 2026-12-10T14:58:03.972045+00:00
- actor: claude-code
  id: 01m9g7cna2v81ttcs0jtsn7xcy
  text: |-
    ### finish iteration 1 — clean
    - implement: changed — static SDL; marks from CodeContextToolDefinition (the three tool types conform; no copy of their operations); schemaParts(); public schemaOnlyGroup() on SchemaOnlyGraphQLEndpoint
    - test: green — Extras 379c99a: swift test 1402/124; IntegrationTests 25/18, 0 skipped; build; lint
    - commit: 5b80359 (branch schema-only-group)
    - review: clean — 0 findings
    - merge: to main now; then rebase code-tool and step5-old-tools (step5-old-tools removes the three tools, so its marks path replaces CodeContextToolDefinition there).
  timestamp: 2026-12-10T14:58:17.538865+00:00
position_column: done
position_ordinal: ffb980
title: 'Schema-only form of the `code` group: `CodeContextGraph.schemaOnlyGroup()` (no index, no server, no watcher)'
---
Coordinator (swissarmyhammer-f0, 2026-12-10), /tmp/sah-shared/schema-only-group.md. After step 5 the agent composes its one `sah` schema at start, before a session exists, so each package gives its group in a schema-only form. ADDITIVE: to `main` when green (not a step 5 branch).

Waits for Extras: the generic `SchemaOnlyGraphQLEndpoint(name:version:scope:schema:fieldMarks:nameHints:)` and a compare helper — Extras sends the id. (Landed: Extras main 379c99a.)

- [x] `public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup` for the code group: the SAME schema text, field marks, fields, feeds and name hints as `catalogGroup`; opens no index/store, starts no task, no language server, no watcher, reads no file. Built on Extras' `SchemaOnlyGraphQLEndpoint` (it refuses each call with a coded error; the host binds the real endpoint per call with `GraphQLCatalogGroup.with(endpoint:)`).
- [x] The schema and the marks today come from a live `CodeContextGraph(context:)` (the SDL from `CodeContextGraphAPI`, the marks from the @Operation types). Make both derivable without a context (the resolver/operating is only needed at a call).
- [x] Test: `schemaOnlyGroup()` equals `catalogGroup` of a live graph — the schema text, each mark, the hints, fields and feeds (Extras' compare helper); and building it touches no file system / starts nothing (e.g. no temp dir needed; a spy).
- [ ] Full run, review, merge to main; append the main id to /tmp/sah-shared/schema-only-group.md with `>>`; tell foundationmodelsacpagent-76 and the coordinator; rebase `code-tool` and `step5-old-tools` on it. #cross-repo