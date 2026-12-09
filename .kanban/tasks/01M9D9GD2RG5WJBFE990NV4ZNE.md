---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9d9nzrv87efq88hn0e7v486
  text: |-
    Research:
    - `swift package update FoundationModelsExtras` at root and `--package-path IntegrationTests` both resolve main at b6f1cab. Package.resolved is gitignored in both packages (.gitignore:7), so the pin is local resolved state only; no tracked file changes for it.
    - Extras b6f1cab `Descriptions.generated(group:holding:countedFilters:form:)` for `.graph`: queryType "The queries of the group code.<counted>", mutationType "The mutations of the group code. Each one says what it does.", field "The group code.". <counted> comes from the STATIC `countedFiltersLine(of:)` whose field defaults to `list`, so with countedFilters [""] the query text is "The queries of the group code. The total of list is a number for: each request." The group has no `list` (only `search`); the instance `countedFiltersLine` names `search` for such a group, but the generator does not use it. That is an Extras inaccuracy, out of scope here.
    - The group check (`GraphQLCatalogGroupConformance.problems(graphGroup:)`) has no description-override problem in code at b6f1cab; `theGroupCheckReportsNoProblem` (problems == []) already covers "no problem, no override".
    - Only test asserting the old texts: `CodeContextGraphGroupTests.theGroupStatesItsOwnDescriptions` (expects descriptions != generated). No golden of the group texts exists; endpoint golden is Tests/.../Goldens/codeContext.graphql (group texts not in the endpoint SDL).
  timestamp: 2026-12-09T11:40:37.019846+00:00
- actor: claude-code
  id: 01m9da4nqgj10pr48jf46pq4jc
  text: |-
    ### implement — changed
    - evidence: 2 files — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift (removed `groupDescriptions` and the `descriptions:` argument), Tests/FoundationModelsCodeContextTests/CodeContextGraphGroupTests.swift (`theGroupStatesItsOwnDescriptions` replaced by `theGroupHasTheGeneratedDescriptions`, which asserts the exact generated texts; watched RED then GREEN). Extras resolved at b6f1cab at root and in IntegrationTests (Package.resolved is gitignored). FolderWatch is still 1d926be in both Package.resolved files. `swift test` 1353 tests / 117 suites passed; `swift test --package-path IntegrationTests` 23 tests / 16 suites passed; `swift format lint` clean; `swift build --build-tests` complete. The only warning is the allowed mlx-swift_Cmlx one. theGroupCheckReportsNoProblem passes. codeContext.graphql golden is unchanged and theSchemaMatchesTheGoldenFile passes.
    - discovery: the generated CodeQuery text says "The total of list is a number for: each request." The group has no `list`, so this is filed as ^8j69g3r (Extras).
    - next: /review
  timestamp: 2026-12-09T11:48:38.256035+00:00
position_column: doing
position_ordinal: '8480'
title: Drop the hand-written `code` group descriptions; use Extras' generated texts (Extras b6f1cab)
---
Extras main b6f1cab (2026-12-09) changes the generated texts of a `.graph` group so they claim no change of items:
- the queries: "The queries of the group code.";
- the mutations: "The mutations of the group code. Each one says what it does.";
- the field: "The group code.".
We wrote our own `GraphQLCatalogGroup.Descriptions` at `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraph+Group.swift:74-82` only because the old generated text said our mutations "change the code". Extras' docs (`SHARED-SURFACES.md:677`) call a hand-written text an override that the group check names.

- [x] Run `swift package update FoundationModelsExtras` at the root and in IntegrationTests, to b6f1cab or later (resolved b6f1cab; FolderWatch stays at 1d926be).
- [x] Remove `groupDescriptions` and pass no `descriptions`, so the generated texts are used. The test `theGroupHasTheGeneratedDescriptions` expects the exact generated texts.
- [x] The group check still reports no problem and names no override. The endpoint golden is byte-identical; no golden of the group texts exists. The one word left ("list" in the query text) is ^8j69g3r, waiting for Extras. #cross-repo #tools