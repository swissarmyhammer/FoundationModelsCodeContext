---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9az8xfpzebxtc45s92ja80y
  text: |-
    ### RELEASED by the coordinator (swissarmyhammer-f0), 2026-12-08 — this task only
    Step 3 is released for THIS task, as an ADDITIVE change, once the code graph cards are on `main` (depends_on). The other step 3 tasks (^yye7mrt, ^9ypd2yh) stay HELD behind gate ^h4h2vmh.
    - Extras origin/main b801a92 has `GraphQLCatalogGroup`, `GraphQLCatalogGroupProviding`, `with(endpoint:)`, the standard `cursor`, `NamePosition.groupField`. Read the pilot: Marketplaces 8c23274.
    - Group name `code`; the `codeContext` endpoint stays the delegate; scope `sessionFolder` (the host maps a session to its endpoint with `with(endpoint:)`).
    - Code is a graph, not a catalog of trashable items. Standard fields (the group states them by omission from `standardFields`): `search` → `searchSymbols` and `cursor` → `cursor` apply. Not applicable: `list` (there is no list of all symbols; `symbols(path:)` takes a path), `show` (`symbol(name:)` is a name lookup that gives a page, not `show(id:)`), `diagnostics` (the standard one is load findings, not LSP diagnostics), and every standard mutation (`add`, `update`, `remove`, `trash`, `restore`, `emptyTrash`). Each graph field is an `extraFields` entry. Feed: `codeChanged` → `changes`.
    - Send the commit id to swissarmyhammer-f0.
  timestamp: 2026-12-08T14:00:14.070326+00:00
- actor: claude-code
  id: 01m9az9m1rvbkfmk97za5tvd8b
  text: |-
    ### Decided by the coordinator (2026-12-08)
    - A non-catalog group states its FORM one time (catalog, or graph/service). Extras chooses the word and the value, and puts it in the group check. WAIT for Extras' id of the form value before setting it; build the rest now.
    - A graph group needs NO standard field and writes no per-field reason: there is NO `standardExceptions` list. (My earlier recommendation is withdrawn.)
    - Confirmed: `search` → `searchSymbols`, `cursor`, the feed `codeChanged`; no list, show, diagnostics, or standard mutation.
    - LSP diagnostics keep a name other than `diagnostics`. `File.diagnostics` is a field of `File`, not a root field, so it does not clash with the standard root `diagnostics`; do not add a root `diagnostics`.
  timestamp: 2026-12-08T14:00:37.176424+00:00
- actor: claude-code
  id: 01m9azabbwq0t0ab7ysmqefnsp
  text: |-
    ### Extras (foundationmodelsextras-4c), design at Extras main 5d50858, part 4, "THE FORM OF A GROUP"
    - A group states its form ONE time: `.catalog` or `.graph`. `code` is `.graph`. The code value `GraphQLCatalogGroup.form` comes with Extras card ^4n9qmey, and Extras will send the id.
    - A `.graph` group needs no standard field. BUT a field that HAS a standard name must have the standard meaning, arguments and result form.
      - Diagnostics: `File.diagnostics` is a field of a node, which Extras names as allowed. There is no root `diagnostics`.
      - `search` → `searchSymbols` must match the standard `search`: `query!`, `first`, `after` → `<Noun>Page { items nextCursor unknownKeys }`. CHECK that `SymbolPage` has `unknownKeys`, or add it in ^hpkkxme. The extra optional `kind` argument must be allowed by the check, or must move into the `query` filter.
      - `cursor` and `codeChanged` apply, because the endpoint has `changes`.
  timestamp: 2026-12-08T14:01:01.052890+00:00
- actor: claude-code
  id: 01m9b2qd6jf5p9qz52b3e0hvsa
  text: |-
    ### Extras id for the form (2026-12-08)
    `GraphQLCatalogGroup.form` landed on Extras main a3b8168; Extras main is now cd1567f. Give the `code` group `form: .graph` with `hasChanges: true`. Run the group check `GraphQLCatalogGroupConformance.problems(...)` (18f6320) on the group in a test. For a `.graph` group it requires no standard field, and it checks that `search` (→ `searchSymbols`) has the standard arguments, including `filter`. Update the Extras pin to a revision that holds cd1567f or later.
  timestamp: 2026-12-08T15:00:34.642054+00:00
- actor: claude-code
  id: 01m9b2r9xcsdgcjn1c6n1eqner
  text: |-
    ### Step 3 first half (coordinator, 2026-12-08). See /tmp/sah-shared/STEP3-first-half.md.
    - The example to follow is Marketplaces 8c23274.
    - A mutation that takes nothing has no argument, so `startLanguageServers` and `stopLanguageServers` take no `input`.
    - A field with a standard name has the standard meaning.
    - Marks from the field view: only if they change nothing for a model today.
    - No `EmptyTrash` rename: this package has no Trash.
    - A requirement that the OLD check adds on the tool side is not built during the hold. Record it as a known issue on ^jj4qjdh.
  timestamp: 2026-12-08T15:01:04.044165+00:00
- actor: claude-code
  id: 01m9be6r4dsf6cmhgptbyjkfqn
  text: |-
    ### Extras 99f06b8
    A `.graph` group can state `countedFilters`. Read the Extras docs for what it means, and state it for the `code` group if `searchSymbols`' `filter` keys (for example `kind`) give exact counts.
  timestamp: 2026-12-08T18:21:11.693337+00:00
- actor: claude-code
  id: 01m9cnktbhrkvb0m8kg1k88239
  text: |-
    ### Research (implement)
    - The internal group `code` of ^fgfb1t1 (`GraphQL/CodeContextGraph+Group.swift`) already has: name, owner, scope `sessionFolder`, `form: .graph`, `hasChanges` (default true), the static SDL (`schema`), standard `search`→`searchSymbols` and `cursor`, every other root field as an `extraFields` entry, the feed `codeChanged`→`changes`, the field marks, and the endpoint closure. `GraphQLCatalogGroupConformance.problems(graphGroup:)` already gives [] in CodeContextGraphFieldMarksTests. This card reuses that one group value.
    - `searchSymbols(query: String!, filter: String, first: Int = 10, after: String): SymbolPage!`, and `SymbolPage { items nextCursor unknownKeys total }`: the standard `search` form. No `kind` argument (kind is a filter key).
    - countedFilters: `searchSymbols` gives `Page.total` from `MetadataSearcher.searchPage`, whose `SearchPage.total` is a non-optional Int (the count of the matches before the cut, or of the slots when the page is not full). So `total` is a number for EACH request, with any filter key (name, qualifiedName, kind, path). The group states `countedFilters: [""]` (the empty filter = each request, no parse needed).
    - FLAG for Extras: `countedFiltersLine` says "The total of list is a number for: …", but a `.graph` group like `code` has no `list`; its counted total is that of `search`. The text that `toolGuidance` gives for `code` thus names a field the group does not have.
    - Descriptions: Extras part 8 says the texts are generated and a hand text is an override that the group check names (not built at bf71d33: the check reads no descriptions). The card and the dispatch ask for the descriptions of `CodeQuery`, `CodeMutation` and the root field; the generated text for a group with no noun ("They change the code") is wrong for `code` (no mutation changes code), and the Marketplaces pilot 8c23274 writes them. So the group states its own `descriptions`.
    - The tool: on `main`, `CodeContextTools.make` gives three bare `OperationTool<CodeContextToolContext>`. `OperationTool.context` is private, so a conformance on `OperationTool` cannot reach a graph, and all three tools share one Context type (three groups `code` → Multitool's `duplicateGroup`). The prevailing pattern (Kanban, Skills, Marketplaces, Rules, Agents) is a tool struct that holds the graph and conforms. So `code_search` (the tool of `search symbol`, the operation of the group's standard search) becomes a wrapper that forwards each conformance of OperationTool (Tool, OperationDescribing, ForkableTool, BackgroundTool) and gives the group; `make` builds one `CodeContextGraph` over the context for it.
  timestamp: 2026-12-09T05:49:54.417267+00:00
- actor: claude-code
  id: 01m9cp5afbwyfqsb63d8jkme3z
  text: |-
    ### implement — changed
    - The one group value of ^fgfb1t1 is now public: `CodeContextGraph.catalogGroup` (`public`). `group(marks:)` now also states `descriptions` (the texts of CodeQuery, CodeMutation and the root field `code`, in `groupDescriptions`) and `countedFilters: [""]` (the total of `searchSymbols` is `SearchPage.total`, which is a number for each request). The form stays `.graph` with changes, `search`→`searchSymbols`, `cursor`, feed `codeChanged`→`changes`, every other root field an extra field, and scope `sessionFolder`. No standardExceptions. There is no SDL change: the golden is byte-identical, and no root field was renamed.
    - The tool: the new internal `Tools/CodeContextGroupTool.swift` wraps the `code_search` OperationTool with one `CodeContextGraph` over the same context, and conforms to `GraphQLCatalogGroupProviding` (`graphQLGroups = [graph.catalogGroup]`). It forwards Tool (name, description, parameters, includesSchemaInInstructions, call), OperationDescribing (operationDescriptors, perform, operationDescriptor(for:)) and BackgroundTool (mount(for:)). It is not ForkableTool on purpose: CodeContextToolContext is not a ForkableContext, so OperationTool.forked() is the same context and the same retry state. `CodeContextTools.make` builds it. Only code_search gives the group, so Multitool's composer does not hit duplicateGroup. No operation was added, and the exposures are unchanged.
    - `searchSymbols` matches the standard `search`: `query!`, `filter`, `first = 10`, `after` → `SymbolPage { items nextCursor unknownKeys total }`. `GraphQLCatalogGroupConformance.problems(graphGroup:)` stays [] (existing test).
    - Tests: CodeContextGraphGroupTests (8 tests: one tool gives it; scope; sdl == schema; marks == endpoint marks; each group field delegates to a root field for Query, Mutation and Subscription; the endpoint runs `{ cursor }` with and without a session; its own descriptions; countedFilters). CodeContextGroupPublicAPITests (2 tests, plain import: a host finds the group on the tools and on the endpoint). CodeContextGroupToolTests (5 tests: call, perform, mount, alias descriptor, schema choice). RED was seen for each, and the 3 forwarding overrides were RED before they were re-added. CodeContextToolsTests: 2 tests now read operations through `any OperationDescribing`, because code_search is no longer a bare OperationTool.
    - Docs: ARCHITECTURE.md has a new section "The group `code`" (new component: CodeContextGroupTool), and docs/tools.md has a note on the group.
    - Runs, all local through /tmp/sah-build-first: `swift test` 1347 tests / 115 suites passed. IntegrationTests 23 tests / 16 suites passed. `swift format lint -s -r Sources Tests` was clean. `swift build --build-tests` built. The only warning was the allowed mlx-swift_Cmlx one.
    - For the coordinator / Extras: `countedFiltersLine` and `toolGuidance` say "The total of list is a number…", but a `.graph` group like `code` has no `list`. Part 8 says a hand-written description is an override that the group check names (not built at bf71d33). ACPAgent still builds its own `CodeContextGraph`, and it can map sessions with `with(endpoint:)`.
    - next: /review
  timestamp: 2026-12-09T05:59:27.979234+00:00
- actor: claude-code
  id: 01m9cpfkn9kfwc1yhdf0r1sshx
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (0000e3e); counts findings 1, confirmed 1, refuted 1, attempted 7, failed 0 — Tests/FoundationModelsCodeContextTests/CodeContextGraphGroupTests.swift:160 (reuse/reuse). Validator rule `code-hygiene/dead-code-swift` is unavailable (code-hygiene has dead-code-{dart,go,python,rust,typescript} and generic dead-code only).
    - next: implement the unchecked item in `## Review Findings (2026-12-09 00:03)`, then re-review.
  timestamp: 2026-12-09T06:05:05.065006+00:00
- actor: claude-code
  id: 01m9cpfxcrpp58mmdy1btk3ah6
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 9 files (public catalogGroup, CodeContextGroupTool wrapper, group tests)
    - test: green — sah-build-first swift test 1347 passed; IntegrationTests 23 passed; lint clean; build ok
    - commit: 0000e3e
    - review: findings — CodeContextGraphGroupTests.swift:160
  timestamp: 2026-12-09T06:05:15.032366+00:00
- actor: claude-code
  id: 01m9cpqy2sm5t70e22zg86j50j
  text: |-
    ### implement — changed
    - Finding CodeContextGraphGroupTests.swift:160 (reuse/reuse) fixed: new test helper `Tests/FoundationModelsCodeContextTests/Support/ToolGroups.swift` — `ToolGroups.collected(from: context)` makes the tools and collects each `GraphQLCatalogGroupProviding` group. It uses a plain `import FoundationModelsCodeContext` (public API only), so the public-API test stays public-only. `CodeContextGraphGroupTests.withGroup` and `CodeContextGroupPublicAPITests.theToolsGiveTheGroupToAHost` both call it; no other test file held the lookup (`oneToolGivesTheGroup` filters providers by tool name, a different check). No production code changed.
    - evidence: `/tmp/sah-build-first swift test` 1347 tests / 115 suites passed; IntegrationTests 23 tests / 16 suites passed; `swift format lint -s -r Sources Tests` clean; `swift build --build-tests` ok. Only warning: the allowed mlx-swift_Cmlx one.
    - next: /review
  timestamp: 2026-12-09T06:09:37.881581+00:00
- actor: claude-code
  id: 01m9cpydsgf1sywjbgfyp3z80s
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (e05e03a) — 0 findings (attempted 7, failed 0, skipped 0); the prior finding was already checked. Note: the code-hygiene/dead-code-swift rule is not loaded (code-hygiene has only dead-code, dead-code-dart/-go/-python/-rust/-typescript).
    - next: none; task moved to done
  timestamp: 2026-12-09T06:13:10.576957+00:00
- actor: claude-code
  id: 01m9cpynmfz9sw5xqghwd1htm0
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 3 test files (one shared ToolGroups helper)
    - test: green — sah-build-first swift test 1347 passed; IntegrationTests 23 passed; lint clean; build ok
    - commit: e05e03a (on top of 0000e3e)
    - review: clean — 0 findings
  timestamp: 2026-12-09T06:13:18.607843+00:00
depends_on:
- 01M9ASAZ17JSFK7QJRVNPS30RW
- 01M9ASB2PZJT19ERXTFBXVTGRD
- 01M9ASB562D41NH0NTK09D8371
- 01M9ASB91DPPGVE4HSMHPKKXME
- 01M9ASBCGS25SABA2DY72Y971R
position_column: done
position_ordinal: ff9f80
title: 'Step 3 (HELD): give the `code` group (GraphQLCatalogGroupProviding)'
---
HELD until the coordinator releases step 3 for this package. Needs the Extras step 1 ids: `GraphQLCatalogGroup`, `GraphQLCatalogGroupProviding`, `GraphQLEndpointScope`, `toolGuidance` / `mapLine` (Extras `docs/SHARED-SURFACES.md` 035050d, parts 3, 5, 8, 9). Part of ^qyba2gf. Also needs the code graph tasks of this board, so the group has its fields.

- [x] Give the group `code` (nouns: symbol, project; owner CodeContext; scope `sessionFolder`) with the static SDL of the `codeContext` endpoint, its non-standard fields (the graph), its feed `changes(after:)` (root `codeChanged(after:)` is made by Multitool), its field marks, and a resolver `(session?) -> any GraphQLEndpoint`.
- [x] Write the descriptions of `CodeQuery`, `CodeMutation` and the root group fields.
- [x] Do NOT rename a root field of the endpoint; its resolvers and goldens stay (part 5).
- [x] This package has no Trash, so the `EmptyTrashInput` → `EmptyTrash<Nouns>Input` rename of step 3 does not apply; say so in the group check exceptions if the check asks. (The `.graph` check asks for none; there is no standardExceptions list.) #cross-repo #tools

## Review Findings (2026-12-09 00:03)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 7 file(s) reviewed, 4 not reviewed.

> 2 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 2 file(s)

> 2 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `docs/tools.md` — no validator matches this file

- [x] `Tests/FoundationModelsCodeContextTests/CodeContextGraphGroupTests.swift:160` `reuse/reuse` — `withGroup` repeats the group-collection expression that `CodeContextGroupPublicAPITests.theToolsGiveTheGroupToAHost` also builds, so the group-from-tools lookup now lives in two test files. Use the same shared helper as the finding above for this lookup, so the rule that picks the group from the tools is written once.
