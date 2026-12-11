---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9jpxzv8j1197ws5bg1dqxmr
  text: |-
    ### implement — stuck
    - evidence: swift build --build-tests exit 0; swift test 1442 tests in 127 suites passed; swift test --package-path IntegrationTests 25 tests in 18 suites passed; only warning is the one CLAUDE.md allows. Files: Package.resolved, IntegrationTests/Package.resolved (Extras revision only, no other pin moved), ARCHITECTURE.md, GraphQL/CodeContextGraph.swift (makeSDL removed, makeSchema now internal), GraphQL/CodeContextGraphSchemaParts.swift, GraphQL/CodeContextGraph+Group.swift, CodeContextGraphSchemaPartsTests.swift, CodeContextGraphGateTests.swift. Not committed.
    - blocker (criterion 3 and its test only): the codeContext schema has NO argument and NO input field of a custom scalar type (DateTime, JSON, ID are output only). Thus no call can leave one out, and a pass test cannot be written without adding such an input to the public schema, which the card does not ask for.
    - what is covered instead: noInputOfTheSchemaHasACustomScalarType proves the set of such inputs is empty (and fails when one is added); aCallThatReliesOnASchemaDefaultPassesTheGateOfAHost now runs the gate over the live and the schema-only endpoint with `rebuildIndex(input: {})` (a left-out enum input field, not a custom scalar).
    - other places checked: the only gate schema in Sources is `GraphQLGateSchema(schema: api.schema.schema)` in the CodeContextGraph init (already Swift-built); the only SchemaOnlyGraphQLEndpoint is in schemaOnlyGroup(). buildSchema(source:) appears only in tests that read type and field names, never for a gate.
    - next: coordinator decides whether the empty-set proof satisfies criterion 3. Criteria 1 and 2 are done, so the work is ready for /review once that is accepted.
  timestamp: 2026-12-11T14:08:22.888145+00:00
position_column: doing
position_ordinal: '80'
title: 'Move to Extras c2d9f075: `SchemaOnlyGraphQLEndpoint.init` requires `executableSchema:`'
---
From the coordinator (swissarmyhammer-4e, 2026-12-11). Extras main c2d9f075c203922c78cb608a37266e8e04229e5a: `SchemaOnlyGraphQLEndpoint.init` requires `executableSchema:`. CodeContext 440a830 calls it without, so consumers of this package cannot pin that Extras. Kanban and Multitool wait on this.

## What
- Pin Extras c2d9f075 in both Package.resolved files; move no other package unless required (say which). Never a plain `swift package update`.
- Pass the schema that the resolvers run on, built in Swift (`api.schema.schema`, as `CodeContextGraph.executableSchema` gives it) — never one from `buildSchema(source:)`, or the gate refuses a call that leaves out an optional custom-scalar input.
- Check every other place that builds a gate schema or an endpoint for the same thing.

## Acceptance Criteria
- [x] Builds and tests pass on c2d9f075.
- [x] The schema-only endpoint is given a Swift-built executable schema.
- [x] The codeContext schema has no input of a custom scalar type (a test fails when one is added), and a call that leaves out an optional input with a default passes the gate, through the schema-only endpoint and the live one. (Reworded 2026-12-11: the first wording asked to leave out a custom-scalar input, and the schema has none.)

## Tests
- [x] A test for each criterion. #cross-repo #security