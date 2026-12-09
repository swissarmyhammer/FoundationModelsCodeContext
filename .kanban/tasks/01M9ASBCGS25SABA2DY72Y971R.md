---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9awd4ybx96ny5r29mw2f65h
  text: |-
    ### User decision (2026-12-08), replaces the trust item of this card
    The "external client" concept goes: one kind of connection, a valid token has full access. Build `startLanguageServers`, `stopLanguageServers` and `rebuildIndex` with NO trust check and no `EXTERNAL_CLIENT_READ_ONLY`. The endpoint already ignores the `viewer` argument (`CodeContextGraph.swift:118`, `:139`, `viewer _:`), so there is no older trust read to remove.
  timestamp: 2026-12-08T13:10:07.051674+00:00
- actor: claude-code
  id: 01m9bmv257drxx86p8qjmt92tt
  text: |-
    ### FolderWatch pin (agentviewkit-0b, 2026-12-08): take it at the start of this task
    FolderWatch main 564c0b9 fixes a start cost: each watcher's start resolved every absent folder of the process on the one serial queue, which made the cost grow as N². Now an absent folder is resolved once, when it is watched; a marker pause only probes; and a burst of watches shares one first pass. There is no API change. Run `swift package update FolderWatch` (root and IntegrationTests) to 564c0b9 or later, in the same commit as this task's code, and confirm the watcher tests stay green.
  timestamp: 2026-12-08T20:17:08.775511+00:00
- actor: claude-code
  id: 01m9c2k5cbdcdpkd79h0gmkkgg
  text: |-
    ### Research (implement, 2026-12-08)
    - FolderWatch: `swift package update FolderWatch` at root and IntegrationTests resolved main 1d926be (holds 564c0b9). NOTE: `Package.resolved` is gitignored in both packages (commits 674553d, d7a1ffd), and Package.swift tracks `branch: "main"`, so the update has no tracked diff to commit; the pin lives only in the local resolved files.
    - Data: `projects` reads `detectProjects()` (`DetectedProject { language, directory }`), `status` reads `indexStatus()` (`IndexProgress`), `languageServers` reads `lspStatus()` (`ServerStatus { command, state: LSPDaemonState }`). The SDL sketch fields (kind/buildCommand/…, state/filesTotal/…) have no data behind them; the types mirror the tool results instead.
    - `RebuildLayer` cases are treeSitter, lsp, embedding, all → GraphQL `TREE_SITTER LSP EMBEDDING ALL`, default ALL.
    - `CodeContext.rebuildIndex` waits for an index pass, thus `rebuildIndex` can give `IndexStatus` read after it.
    - Coordinator (mid-task): each mutation gets exactly the facts of its operation (`start lsp`, `stop lsp`, `rebuild index` declare none today) and calls the operation's code path. Extras d3aa6fd has no field-level facts in the GraphQL toolkit, so the mutations route through a shared static of each operation type.
    - File edge: a project names a directory and a server names a command, so a `File` edge does not fit either; the two new nodes link to each other instead (`Project.languageServer`, `LanguageServer.projects`).
  timestamp: 2026-12-09T00:17:29.995622+00:00
- actor: claude-code
  id: 01m9c61zn4z6frb9atzke5v9y6
  text: |-
    ### implement — changed
    - evidence: new `GraphQL/CodeContextGraphManagementTypes.swift`, `GraphQL/CodeContextGraphManagementSchema.swift`, `GraphQL/CodeContextGraphResolver+Management.swift`; `GraphQL/CodeContextGraph.swift` (builder + doc); the six `Tools/Index/*Operation.swift` each gain a static `run` that both the tool and the field call (coordinator: field → operation one to one; the operations declare no facts, so the fields carry none); `ARCHITECTURE.md` (the field-is-an-operation rule, no trust check). Tests: new `CodeContextGraphManagementTests.swift` (18), new `Support/FakeRustServer.swift` (moved out of `CodeContextStartTests.swift`, which now uses it), removed `theSchemaHasNoMutation`; golden recorded (+148, no deletions). FolderWatch resolved main 1d926be (holds 564c0b9) at root and IntegrationTests; Package.resolved is gitignored, so no tracked diff. Runs: `/tmp/sah-build-remote swift test` 1313 tests / 110 suites green; `--package-path IntegrationTests` 23 tests / 16 suites green; `swift format lint -s -r Sources Tests` clean; `/tmp/sah-build swift build --build-tests` clean. The only warning anywhere is the allowed mlx-swift_Cmlx missing creator one.
    - deviations from the SDL sketch, from real data: `Project { language path languageServer }` (DetectedProject has no build/test commands), `IndexStatus` mirrors `IndexProgress`, `LanguageServer.state` is the enum `LanguageServerState` with `pid`, `error`, `attempts`, `languages`, `projects`; `RebuildLayer` also has `EMBEDDING` (a case of the engine enum). No `File` edge: a project names a folder and a server a command.
    - finding: Swift 6.4.2 crashes in SILGen on `Languages.all...map(\.name)` (a key path over an existential metatype); a closure avoids it.
    - next: /review
  timestamp: 2026-12-09T01:18:01.380865+00:00
- actor: claude-code
  id: 01m9c7pehjvp54t92w0c3hf5zx
  text: |-
    ### test — red (orchestrator ruling)
    The remote IntegrationTests run failed 2 of 23: `RealFSEventsWatcherTests`, two tests that polled 30 s and saw no event. A run of those two alone passed, and so did a second full run. Per the rule, a run is not repeated to prove a test stable, so a failure that passes on rerun is RED, not green. This card moved FolderWatch to 1d926be (564c0b9 and later changed how a watch starts: absent folders resolved once, marker pauses only probe, a burst of watches shares one first pass). These are exactly the tests that exercise it.

    Next: find the cause before commit.
    (a) Does the new FolderWatch start deliver a first event later, or drop one, for a root that the test creates or moves into place just after `watch`?
    (b) Is the 30 s poll a number with no source, and does it hide a missing event rather than a slow one?
    (c) Compare with the previous FolderWatch revision.
    Fix the cause in this repo, or report it to agentviewkit-0b (FolderWatch's owner) with a reproduction.
  timestamp: 2026-12-09T01:46:40.562789+00:00
- actor: claude-code
  id: 01m9c87z79dtmgdk8atqpsef5m
  text: |-
    ### Research: the RealFSEventsWatcherTests red (implement, 2026-12-08)
    - Pins: local FolderWatch reflog 6473c56 -> 1d926be (2026-12-08 18:13). Remote m3u1 copy (sah-remote/26b231d13f) IntegrationTests reflog: 6473c56 from 14:33, 1d926be from 19:14.
    - Timings on m3u1 (saved outputs of this session's runs): old pin 6473c56, full suite 15:11: moved-folder test passed after 16.373 s. New pin 1d926be, full suite 19:27: both tests failed after 30.640 / 30.650 s. New pin, the two alone 19:33: both passed after 14.444 / 14.445 s. Local (this Mac, load 12.8), new pin, the two alone: both passed after 0.945 s.
    - The two tests end at the same instant in each run (14.444/14.445, 30.640/30.650): they share one FSEvents stream (FSEventsFileEventSource.sharedWatcher), and its first group came for both roots at once. The wait is the stream's first delivery, not the logic of one watch.
    - m3u1 load at 19:52: 73.86 75.00 56.91 on 32 processors.
    - FolderWatch diff 6473c56..1d926be read: startWaiting/watchEachFolder start logic is the same except a covered add no longer throws; startMarkers is a no-op only while the first pass is pending (that pass reads markerTargets when it runs); the first pass skips findAppearedFolders, which only touches absent folders. Both roots of the tests exist at the watch, so the absent-folder changes do not reach them. No path found by reading where a present root misses its marker or its events.
    - Test design: Watcher.start() returns before FolderWatcher.watch runs (FSEventsFileEventSource.start returns a Task subscription, Watcher.swift deliverChanges). registrationDelay (500 ms) therefore does not wait for registration and has no source. deliveryBudget (30 s) cites a 2026-09-29 measurement (commit 25580e4) of a bare FSEvents stream at load 16-24, only in prose, and that measurement also recorded 2 of 6 writes with no event in 60 s.
  timestamp: 2026-12-09T01:56:14.697606+00:00
- actor: claude-code
  id: 01m9c8h7vwcmpb6s2cppvpg196
  text: |-
    ### implement — stuck
    - evidence: no fault found in FolderWatch 1d926be or in this repo's code. A deterministic scratch probe (since deleted) used GivenFolderEvents + GivenClock with one shared FolderWatcher. It started two roots through FSEventsFileEventSource in a burst while the first stream start was held, and wrote a file and moved a folder in before either watch began. The probe passed in 0.22 s on m3u1: the shared first pass marked both roots (markers=[a, b/root]), there were 2 starts, and both handlers got the proof compare (`.eventsLost`). So a burst does not drop a marker or a compare.
    - The red is fseventsd's first delivery to a new stream on m3u1 (load 74 on 32 processors). The old pin 6473c56 also took 16.4 s for the moved-folder test there, at 15:11. The new pin took 14.4 s with the two tests alone, then over 30 s in the failing full run. In each run the two tests finish at the same moment because they share one stream. Local runs (load 13) take 0.945 s.
    - Test defects. In RealFSEventsWatcherTests.swift, `registrationDelay` (500 ms) has no source and waits for nothing, because Watcher.start() returns before FolderWatcher.watch runs. `deliveryBudget` (30 s) cites only a bare-FSEvents measurement from 2026-09-29 (25580e4), and that same measurement saw 2 of 6 writes get no event in 60 s. The measured passing latencies on m3u1 (14-16 s) leave less than 2x margin.
    - Needs a decision (a human must pick): (a) run IntegrationTests on an unloaded host (SAH_REMOTE_EXCLUSIVE=1 /tmp/sah-build-remote, or locally); the script names this for "a full run whose time limits a loaded Mac breaks". (b) Redesign the two tests: wait for the root's proof (FolderWatch `states`/`stateChanges` → `.live`, through a FolderWatcher the test owns) instead of registrationDelay, and give the event wait a sourced bound. Changing the 30 s number without a new measurement is not allowed.
    - next: decision on (a) or (b); FolderWatch needs no report to agentviewkit-0b.
  timestamp: 2026-12-09T02:01:18.460279+00:00
- actor: claude-code
  id: 01m9c8j744j165mv5s89k02way
  text: |-
    ### Ruling on the RealFSEventsWatcherTests failure (orchestrator)
    Cause found, and it is not this card's change: fseventsd first-delivery latency on the overloaded m3u1 (load 74/32). The old FolderWatch pin was as slow there (16.4 s). The tests pass locally in 0.945 s, and a deterministic burst test showed no missed event. The tests' own defects (an unsourced 500 ms wait that waits for nothing, and a 30 s bound that cannot tell lost from slow) go to a new card. For this card, the integration suite runs ONCE on this Mac through /tmp/sah-build, as the remote runner itself allows for a run whose time limits a loaded Mac breaks. That run decides.
  timestamp: 2026-12-09T02:01:50.468137+00:00
- actor: claude-code
  id: 01m9c8zx5v2z1v6ececasfp11m
  text: |-
    ### review — findings
    - evidence: review sha HEAD~1..HEAD (b7a3e58); 2 findings (2 confirmed, 2 refuted, 0 failed, 0 skipped) — Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphManagementTypes.swift:84, Tests/FoundationModelsCodeContextTests/CodeContextStartTests.swift:456
    - next: implement both items in the 2026-12-08 20:05 Review Findings section; task stays in review
  timestamp: 2026-12-09T02:09:19.035936+00:00
- actor: claude-code
  id: 01m9c90eft2rx98ndrnz25kq80
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 3 new GraphQL sources, 6 index operations share `run`, management queries and mutations, FakeRustServer, golden
    - test: green — remote swift test 1313 passed; IntegrationTests 23 passed locally, once (the remote failure was m3u1 FSEvents latency, ruled on above; test defects in ^kd9vcrh); lint clean; local build ok
    - commit: b7a3e58
    - review: findings — GraphQL/CodeContextGraphManagementTypes.swift:84, CodeContextStartTests.swift:456
  timestamp: 2026-12-09T02:09:36.762947+00:00
- actor: claude-code
  id: 01m9c98zn4byz70nn2npjc8q0f
  text: |-
    ### Picked up review findings 2026-12-08 20:05 (implement)
    - Finding 1: `CodeContextGraphServerState` becomes an enum with `running(pid: Int)` and `failed(error: String, attempts: Int)` (non-optional payloads: `LSPDaemonState` carries non-optional `pid: Int32`, `reason: String`, `attempts: Int`). It keeps the computed `state`, `pid`, `error`, `attempts`; `CodeContextGraphLanguageServer` forwards them, so the schema and golden do not change. The raw-value enum `CodeContextGraphLanguageServerState` stays: Graphiti's `Enum` needs a String raw value and associated values cannot have one.
    - Finding 2: the same two-line pair also sat in `CodeContextGraphManagementTests.withRustGraph`. One helper `FakeRustServer.writeWorkspace(root:binaryDirectory:)` now serves all three sites; `writeProjectMarker` and `writeBinary` became private to it.
  timestamp: 2026-12-09T02:14:16.484618+00:00
- actor: claude-code
  id: 01m9cbcenwwtfkmqqjzs4bn8zz
  text: |-
    ### implement — changed
    - evidence: 4 files. `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphManagementTypes.swift` (`CodeContextGraphServerState` is now an enum with `running(pid: Int)` and `failed(error: String, attempts: Int)`; it computes `state`, `pid`, `error` and `attempts` from the case, and the private init that took any combination is gone). `Tests/FoundationModelsCodeContextTests/Support/FakeRustServer.swift` (new `writeWorkspace(root:binaryDirectory:)`; `writeProjectMarker` and `writeBinary` are private). `CodeContextStartTests.swift` (`makeRustContext` and the failed-install test call the helper). `CodeContextGraphManagementTests.swift` (`withRustGraph` calls the helper; 2 new tests, `aFailedDaemonGivesTheFailedCaseWithItsReasonAndItsAttempts` and `aRunningDaemonGivesTheRunningCaseWithItsPid`, which failed to compile first because the cases did not exist yet). The golden is byte-identical (`git diff` on Goldens is empty). Runs: `/tmp/sah-build-remote swift test`: 1315 tests in 110 suites passed. IntegrationTests run locally through /tmp/sah-build: 23 tests in 16 suites passed. `swift format lint -s -r Sources Tests` is clean. `/tmp/sah-build swift build --build-tests`: Build complete. The only warning is the allowed mlx-swift_Cmlx missing creator one.
    - next: /review
  timestamp: 2026-12-09T02:51:07.324508+00:00
- actor: claude-code
  id: 01m9cdnf1qg150pcz4be242k0e
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (7a35854) — 0 findings (attempted 7, confirmed 0, refuted 0, failed 0); 4 files reviewed, 4 .kanban/ files excluded by .reviewignore; all prior Review Findings items checked. Note: validator rule `code-hygiene/dead-code-swift` is unavailable (code-hygiene has only the generic `dead-code` rule plus dart/go/python/rust/typescript variants).
    - next: none — task moved to done
  timestamp: 2026-12-09T03:30:59.767967+00:00
- actor: claude-code
  id: 01m9cdnw11vf56haztavfe8nqs
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — 4 files (state enum with payloads, one writeWorkspace fixture helper)
    - test: green — remote swift test 1315 passed; IntegrationTests 23 passed locally; lint clean; build ok
    - commit: 7a35854 (on top of b7a3e58)
    - review: clean — 0 findings
    - push: HELD on purpose. b7a3e58 adds three mutations without operation marks, and Extras c66f7ba denies unmarked mutations (`UNMARKED_MUTATION`). Dependents track our `main` by branch, so b7a3e58 and 7a35854 are pushed together with ^fgfb1t1, which marks every root field.
  timestamp: 2026-12-09T03:31:13.057497+00:00
depends_on:
- 01M9ASA54CX26MDW8NXV652405
position_column: done
position_ordinal: ff9c80
title: 'Code graph: projects, index status, language servers, and the management mutations'
---
Part of ^qyba2gf. Build after the SDL design ^v652405. Additive to the `codeContext` endpoint.

- [x] Query `projects` → `[Project]` (the field of the tool operation `detect projects`, exposure both).
- [x] Query `status` → `IndexStatus`.
- [x] Query `languageServers` → `[LanguageServer]` (was `get lsp_status`).
- [x] The first `Mutation` type of the endpoint: `startLanguageServers`, `stopLanguageServers`, `rebuildIndex(input: RebuildIndexInput!)` with `RebuildLayer`. GraphQL only. (Trust item replaced by the user decision in the comments: NO trust check.)
- [x] Tests through the endpoint; update the schema golden (additive only). #tools

## Review Findings (2026-12-08 20:05)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 14 file(s) reviewed, 12 not reviewed.

> 10 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 10 file(s)

> 2 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `Tests/FoundationModelsCodeContextTests/Goldens/codeContext.graphql` — no validator matches this file

- [x] `Sources/FoundationModelsCodeContext/GraphQL/CodeContextGraphManagementTypes.swift:84` `swift/state-modeling` — `CodeContextGraphServerState` stores a lifecycle `state` enum beside three independent optionals, `pid: Int?`, `error: String?` and `attempts: Int?`. Those values belong to specific cases only: `pid` to `.running`, and `error` and `attempts` to `.failed`. The type therefore admits impossible states such as `.notStarted` with a pid, or `.running` with an error. The private initializer at lines 121-128 accepts any combination, so nothing stops one from being built. Model the case-specific values on the state itself, for example `enum CodeContextGraphServerState { case notStarted, notFound, installing, starting, running(pid: Int?), failed(error: String?, attempts: Int?), shuttingDown }`, and derive the GraphQL `pid`, `error` and `attempts` fields from the case in the `LanguageServer` object. The flat GraphQL fields can stay, because they are computed from the enum rather than stored beside it.
- [x] `Tests/FoundationModelsCodeContextTests/CodeContextStartTests.swift:456` `duplication/duplication` — The two-line Rust fixture setup (`writeProjectMarker(in: root)` then `writeBinary(in: binaryDirectory)`) is copied verbatim from `makeRustContext`. The copies can drift: a change to one fixture step, such as the marker or binary layout, would have to be made in both places. Extract one helper, for example `FakeRustServer.writeWorkspace(root:binaryDirectory:)` that calls both writers, or a private `writeRustFixture(root:binaryDirectory:)` in `CodeContextStartTests`. Call it from `makeRustContext` and from the failed-install test, and delete both inline copies.
