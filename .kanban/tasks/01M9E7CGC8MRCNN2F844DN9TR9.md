---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9ed3pshjdkmjqryjk90xmcs
  text: |-
    Research (implement):
    - FolderWatch moved 1d926be -> 7239247 (main; contains 056040f, newer by one commit ^d8rnmyg start-queue fix) with `/tmp/sah-build swift package update FolderWatch` and `swift package --package-path IntegrationTests update FolderWatch` only. Both Package.resolved files (gitignored) read revision 7239247247ce5ddabcc30c6da6e238f1bceffe68.
    - FolderWatch changes since 1d926be read (git log 1d926be..7239247, 18 commits): new `FolderWatcher.liveSystemWatcherCount`, `SystemFolderEvents.liveStreamCount`, `FolderEventService.isSystemService` (default `false` in a protocol extension; SystemFolderEvents gives `true`), start/teardown queues, GivenClock/GivenFolderEvents test-support additions. Nothing breaks us: this package implements no `FolderEventService` of its own; it uses `FolderWatcher(events:clock:)`, `watch(_:)`, `WatchedFolder.changes/stop()`, `FolderChanges`, `GivenFolderEvents`, `GivenClock` — all unchanged in signature. A second live system watcher now logs a warning, which stops nothing.
    - Count before: `git grep -n -E "FolderWatcher\(|FSEventStreamCreate" -- Sources` = 1 (Sources/FoundationModelsCodeContext/Index/Watcher.swift:787 `public static let sharedWatcher = FolderWatcher()`).
    - Defaults that reached it: `FSEventsFileEventSource.init(watcher: = sharedWatcher)`, public `Watcher.init(... eventSource: = FSEventsFileEventSource())`, public `CodeContext.init(rootDirectory:embedder:selection:autoInstall:eventSource:indexDirectory:)` and internal general init, public `CodeContextManager.init(embedder:selection:autoInstall:eventSource:indexDirectory:)` and internal general init.
    - RED: a test that made a `CodeContext` through the public init with no event source and compared `FolderWatcher.liveSystemWatcherCount` before/after FAILED (`after == before` false): the default made `sharedWatcher`, a system watcher of this package. After the change that call no longer compiles (the argument is required), and the final test injects the host watcher.
    - Unit tests that relied on the default (and so silently started a real FSEvents watch through sharedWatcher): DiagnosticsReportPublicVisibilityTests, CallerEmbedderPublicAPITests, CodeContextGroupPublicAPITests, CodeContextRootDirectoryPublicVisibilityTests, CodeContextToolsPublicAPITests, SharedEmbedderTests; IntegrationTests IntegrationSupport.withLiveContext. None tests the watch; each now gives `eventSource: nil`.
  timestamp: 2026-12-09T21:59:46.737084+00:00
- actor: claude-code
  id: 01m9ed9k7ftp328vtj1rxz870m
  text: |-
    Implementation landed (uncommitted, branch one-watcher).

    Counts — `git grep -n -E "FolderWatcher\(|FSEventStreamCreate" -- Sources`: before 1 (Index/Watcher.swift:787 `public static let sharedWatcher = FolderWatcher()`), after 0.

    Count test: Tests/FoundationModelsCodeContextTests/OneFolderWatcherTests.swift (plain `import FoundationModelsCodeContext`, public API only). `@Suite(.serialized)`; both tests share one process-lived `static let hostWatcher = FolderWatcher()` (real SystemFolderEvents, so it IS in `FolderWatcher.liveSystemWatcherCount`; `#require(before >= 1)` proves the count is meaningful). (1) making a `CodeContext` with `FSEventsFileEventSource(watcher: hostWatcher)` leaves the count unchanged; (2) a `CodeContextManager` with that source that opens (and starts) a context via `context(for:)` leaves it unchanged. The count is process-global: no watcher is released during the suite (shared static), the suite is serialized, and no other unit test makes a system watcher any more (FSEventsFileEventSourceTests uses GivenFolderEvents, not counted; the 6 tests that used the default now give `eventSource: nil`). Test (2) starts a real FSEvents watch of a temp root through the shared watcher (fast; it reads only the count, waits for no event).

    Examples: CodeContextExample and ManagerExample are hosts: each makes the one `FolderWatcher()` of its process (Package.swift adds the FolderWatch product to both example targets). IndexBenchmark gives `eventSource: nil` (cold pass of a copy that does not change). Docs: README (example + paragraph), ARCHITECTURE (new section "One folder watcher, from the host" — the ownership rule is now documented there), docs/language-servers.md, docs/multiple-repos.md, plan.md, all doc comments.

    ## Public API changes for ACPAgent `watcher/one` (file:line on this branch)

    1. REMOVED `FSEventsFileEventSource.sharedWatcher` — was Sources/FoundationModelsCodeContext/Index/Watcher.swift:787 `public static let sharedWatcher = FolderWatcher()`.
    2. Sources/FoundationModelsCodeContext/Index/Watcher.swift:792
       before: `public init(watcher: FolderWatcher = FSEventsFileEventSource.sharedWatcher)`
       after:  `public init(watcher: FolderWatcher)`
    3. Sources/FoundationModelsCodeContext/CodeContext.swift:1495 (param at :1500), `CodeContext where Connection == ProcessLanguageServerConnection`
       before: `public init(rootDirectory: URL, embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)? = FSEventsFileEventSource(), indexDirectory: URL? = nil) async throws`
       after:  `public init(rootDirectory: URL, embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)?, indexDirectory: URL? = nil) async throws`
    4. Sources/FoundationModelsCodeContext/CodeContextManager.swift:509 (param at :513), `CodeContextManager where Connection == ProcessLanguageServerConnection`
       before: `public init(embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)? = FSEventsFileEventSource(), indexDirectory: (@Sendable (URL) -> URL)? = nil) async`
       after:  `public init(embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)?, indexDirectory: (@Sendable (URL) -> URL)? = nil) async`
    5. Sources/FoundationModelsCodeContext/Index/Watcher.swift:282 (param at :285), `public actor Watcher`
       before: `public init(store: Store, rootDirectory: URL, eventSource: any FileEventSource = FSEventsFileEventSource(), clock: ..., debounceInterval: ..., tracer: ..., nudgeWorkers: ...)`
       after:  `public init(store: Store, rootDirectory: URL, eventSource: any FileEventSource, clock: ..., debounceInterval: ..., tracer: ..., nudgeWorkers: ...)`
    (Internal general inits of CodeContext :262/:265 and CodeContextManager :150/:154 also lost the default.)

    What ACPAgent writes: every `CodeContext(...)` / `CodeContextManager(...)` call adds `eventSource: FSEventsFileEventSource(watcher: HostFolderWatcher.shared)` (the label goes after `autoInstall:` and before `indexDirectory:`), or `eventSource: nil` on purpose for no watch. Any `FSEventsFileEventSource()` becomes `FSEventsFileEventSource(watcher: HostFolderWatcher.shared)`; any `FSEventsFileEventSource.sharedWatcher` becomes `HostFolderWatcher.shared`. ACPAgent must import FolderWatch where it names `FolderWatcher`. FolderWatch pin: main 7239247 (contains 056040f).

    Not done by this step (card's last checkbox, coordinator's job): sending the lines to foundationmodelsacpagent-76, review, merge to main.
  timestamp: 2026-12-09T22:02:59.695069+00:00
- actor: claude-code
  id: 01m9ed9qndmvrr8ce72rfaefxe
  text: |-
    ### implement — changed
    - evidence: 23 files — Sources/FoundationModelsCodeContext/{Index/Watcher.swift, CodeContext.swift, CodeContextManager.swift}; Tests/FoundationModelsCodeContextTests/{OneFolderWatcherTests.swift (new), CallerEmbedderPublicAPITests, CodeContextGroupPublicAPITests, CodeContextRootDirectoryPublicVisibilityTests, CodeContextToolsPublicAPITests, DiagnosticsReportPublicVisibilityTests, SharedEmbedderTests}.swift; IntegrationTests/.../{IntegrationSupport, RealFSEventsWatcherTests}.swift; Examples/{CodeContextExample, ManagerExample, IndexBenchmark}/main.swift; Package.swift; README.md; ARCHITECTURE.md; docs/language-servers.md; docs/multiple-repos.md; plan.md. RED: count test on the default init failed (after != before). GREEN: `/tmp/sah-build swift test --filter OneFolderWatcherTests` 2/2 passed. Full `/tmp/sah-build swift test`: 1371 tests in 119 suites passed, only the allowed mlx "missing creator" warning. `swift build --build-tests --package-path IntegrationTests`: clean (allowed warning only; integration suite not run). Sources count 1 -> 0. FolderWatch 1d926be -> 7239247 in both Package.resolved.
    - next: /review; then send the ACPAgent signature lines (comment above) to foundationmodelsacpagent-76.
  timestamp: 2026-12-09T22:03:04.237849+00:00
- actor: claude-code
  id: 01m9edmgn05vgpc9aj80kyg1vz
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1371 tests in 119 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests — 23 tests in 16 suites passed, 0 skipped, RealFSEventsWatcherTests ran and passed (realFSEventsDetectsFileWriteAndMarksItDirty, realFSEventsFindsEachFileOfAFolderMovedIntoTheRoot); swift build — Build complete, CodeContextExample, ManagerExample, IndexBenchmark built; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift — clean (0 bytes). Only warning: the allowed mlx "missing creator" one.
    - next: review / commit
  timestamp: 2026-12-09T22:08:57.504393+00:00
- actor: claude-code
  id: 01m9edn18gsfhtjya13t57sejr
  text: |-
    ### commit — changed
    - evidence: branch one-watcher, commit after afe1557 (feat(index)!: one shared FolderWatcher; the event source is required)
    - next: review HEAD~1..HEAD
  timestamp: 2026-12-09T22:09:14.512811+00:00
- actor: claude-code
  id: 01m9edsgaj2532x5s10apxgyyg
  text: |-
    ### review — findings
    - evidence: `review sha HEAD~1..HEAD` (d811a92): 1 finding (1 confirmed, 0 refuted) — Tests/FoundationModelsCodeContextTests/OneFolderWatcherTests.swift:23 `test-integrity/test-partitioning`.
    - checks the caller asked for: Sources has 0 `FolderWatcher(`/`FSEventStreamCreate`. No init or func in Sources still defaults `eventSource`/`watcher`; CodeContext, CodeContextManager, Watcher and FSEventsFileEventSource.init(watcher:) all require it. The tests that now pass `eventSource: nil` (CallerEmbedder, CodeContextGroup, RootDirectoryVisibility, ToolsPublicAPI, DiagnosticsReportVisibility, SharedEmbedder, IntegrationSupport.withLiveContext) do not write files after start or wait on watch events, so none lost watch coverage. Parallel soundness: `liveSystemWatcherCount` counts only live watchers on a system service. In the unit target the only one is the static `hostWatcher`, which lives for the whole process; FSEventsFileEventSourceTests uses GivenFolderEvents, which is not counted. So the count is stable under parallel suites.
    - next: fix the finding — move OneFolderWatcherTests into IntegrationTests, or inject a fake seam — then re-review. Sending ACPAgent the lines and merging are the orchestrator's steps after review.
  timestamp: 2026-12-09T22:11:41.010736+00:00
- actor: claude-code
  id: 01m9edsznfyeykc1d0seanxf83
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — 23 files (sharedWatcher removed; eventSource required; OneFolderWatcherTests; FolderWatch 7239247)
    - test: green — swift test 1371/119; IntegrationTests 23/16, 0 skipped (RealFSEventsWatcherTests passed); examples built; lint clean
    - commit: d811a92 (branch one-watcher)
    - review: findings — Tests/FoundationModelsCodeContextTests/OneFolderWatcherTests.swift:23 (real FolderWatcher in the unit target: test-partitioning)
  timestamp: 2026-12-09T22:11:56.719968+00:00
- actor: claude-code
  id: 01m9ee5pak7z0q11m0hmexb0b7
  text: |-
    Finding test-integrity/test-partitioning (OneFolderWatcherTests.swift:23) worked: the suite moved from the unit target to IntegrationTests.

    - Removed Tests/FoundationModelsCodeContextTests/OneFolderWatcherTests.swift, and the static `hostWatcher` with it. Nothing else in the unit target used it. `grep FolderWatcher( Tests` now finds only FSEventsFileEventSourceTests.swift:38 `FolderWatcher(events: GivenFolderEvents, clock: GivenClock())`, which is a fake service and is not in `liveSystemWatcherCount`. No unit test uses `SystemFolderEvents` or `HostFolderWatcher`. The unit target's only FolderWatch dependency is the FolderWatchTestSupport product (the fakes), so root Package.swift was already consistent and did not change.
    - New IntegrationTests/.../SystemFolderWatchers.swift: `@Suite(.serialized) enum SystemFolderWatchers {}`, a parent suite like the existing `ScaleBenchmarks`. Swift Testing applies `.serialized` recursively, so its child suites and their tests run one at a time. RealFSEventsWatcherTests (re-indented into `extension SystemFolderWatchers`, otherwise unchanged; it keeps `.timeLimit(.minutes(3))`) and the new IntegrationTests/.../OneFolderWatcherTests.swift (each test has `.timeLimit(.minutes(1))`) are both children. No other integration test makes a system watcher: `withLiveContext` passes `eventSource: nil`, and the LanguageServerHost helper runs in a separate process.
    - Serialization alone did not make the test sound. The FolderWatch docs say "A released watcher can stay alive for a moment while a job on one of its queues holds it", so a watcher from an earlier test could end between a test's before and after readings. Each test now makes its own host `FolderWatcher()` (no process-lived static) and then calls `settledSystemWatcherCount()`. That polls until `liveSystemWatcherCount == 1` (budget 10 s) and requires it, so `before` is exactly 1 (the card's "1 in a process with one host watcher"). After a CodeContext is made, or a manager opens a context, `after == before`. The context is stopped and the manager is shut down.
    - Run evidence of the serial order: the IntegrationTests log shows OneFolderWatcherTests passed (0.048 s) before RealFSEventsWatcherTests started, both inside SystemFolderWatchers, while other suites ran in parallel.
    - Docs: ARCHITECTURE.md (the one-watcher section now names the integration location and the serialized parent) and the IntegrationTests/Package.swift FolderWatch comment.
    - TDD note: no production code changed. This step moved a test. Its RED was recorded in the first implement pass (the count test failed against the default sharedWatcher).
  timestamp: 2026-12-09T22:18:20.371267+00:00
- actor: claude-code
  id: 01m9ee5tmq1x9fprsepfjt02jy
  text: |-
    ### implement — changed
    - evidence: 6 files — removed Tests/FoundationModelsCodeContextTests/OneFolderWatcherTests.swift; added IntegrationTests/Tests/FoundationModelsCodeContextIntegrationTests/{OneFolderWatcherTests.swift, SystemFolderWatchers.swift}; changed IntegrationTests/Tests/FoundationModelsCodeContextIntegrationTests/RealFSEventsWatcherTests.swift, IntegrationTests/Package.swift (comment), ARCHITECTURE.md. `/tmp/sah-build swift test`: 1369 tests in 118 suites passed (was 1371/119, the 2 moved tests and their suite left). `/tmp/sah-build swift test --package-path IntegrationTests`: 25 tests in 18 suites passed, 0 skipped (OneFolderWatcherTests 2/2, then RealFSEventsWatcherTests 2/2, serially under SystemFolderWatchers). Only warning in either run: the allowed mlx "missing creator" one. `swift format lint -s -r Tests IntegrationTests/Tests IntegrationTests/Package.swift`: clean. Finding flipped to [x].
    - next: /review; then the card's last checkbox (ACPAgent lines, merge) for the orchestrator.
  timestamp: 2026-12-09T22:18:24.791785+00:00
- actor: claude-code
  id: 01m9ee6c9vbsef2js1d8pk8qvh
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1369/118 passed, 0 skipped; swift test --package-path IntegrationTests 25/18 passed, 0 skipped (OneFolderWatcherTests and RealFSEventsWatcherTests under the serialized SystemFolderWatchers suite); lint clean; only the allowed mlx warning (implement step's full runs on this tree)
    - next: commit, review HEAD~1..HEAD
  timestamp: 2026-12-09T22:18:42.875456+00:00
- actor: claude-code
  id: 01m9eean217kvdg485w1cg3tf9
  text: |-
    ### review — clean
    - evidence: `review sha HEAD~1..HEAD` (b5124e2) — 0 findings, 0 confirmed, 0 refuted (7 attempted, 0 failed). Prior finding OneFolderWatcherTests.swift:23 test-integrity/test-partitioning is checked and resolved: the suite moved to IntegrationTests. RealFSEventsWatcherTests and OneFolderWatcherTests are both nested in `@Suite(.serialized) enum SystemFolderWatchers`, and `.serialized` applies recursively to nested suites. No other IntegrationTests file makes a `FolderWatcher()`. Each count test waits until liveSystemWatcherCount == 1 before reading `before`.
    - next: the orchestrator sends foundationmodelsacpagent-76 the exact lines (the new signatures; it passes `HostFolderWatcher.shared`), merges to main, and sends the ids to ACPAgent and the coordinator. That is the card's last open subtask.
  timestamp: 2026-12-09T22:21:02.913729+00:00
- actor: claude-code
  id: 01m9eeb128vfvhjcptpyd1evm7
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — one-watcher test moved to IntegrationTests under the serialized SystemFolderWatchers suite
    - test: green — swift test 1369/118; IntegrationTests 25/18, 0 skipped; lint clean
    - commit: b5124e2 (branch one-watcher)
    - review: clean — 0 findings; prior OneFolderWatcherTests.swift:23 resolved
    - merge: to main now; ACPAgent gets the signatures.
  timestamp: 2026-12-09T22:21:15.208840+00:00
depends_on:
- 01M9E5V4CVPEB4JQCT4TW8ZB5Y
position_column: done
position_ordinal: ffaa80
title: 'One shared FolderWatcher: remove `FSEventsFileEventSource.sharedWatcher`; the watcher is required (FolderWatch 056040f)'
---
Coordinator (swissarmyhammer-f0, 2026-12-09), the user's decision: ONE shared FolderWatcher per app process. `FSEventsFileEventSource.sharedWatcher` (Sources/FoundationModelsCodeContext/Index/Watcher.swift:787) is this package's OWN `FolderWatcher()`, a fifth FSEvents stream beside the host's. No package but the host makes a `FolderWatcher`; the host passes `HostFolderWatcher.shared`; a test gives its own.

Before (git grep, 2026-12-09): one FolderWatcher made in Sources (`Watcher.swift:787 sharedWatcher = FolderWatcher()`); defaults that reach it: `Watcher.swift:795 init(watcher: FolderWatcher = FSEventsFileEventSource.sharedWatcher)`, and the `FSEventsFileEventSource()` defaults documented at CodeContext.swift:1478 and CodeContextManager.swift:500 (check each public init/func that defaults an event source). Tests: IntegrationTests RealFSEventsWatcherTests.swift:108 `FolderWatcher()`; FSEventsFileEventSourceTests.swift:38 with a fake service.

- [x] Move FolderWatch from 1d926be to main 056040f (agentviewkit-0b released it): `swift package update FolderWatch` (root and IntegrationTests) only.
- [x] Remove `sharedWatcher`. `FSEventsFileEventSource.init(watcher:)` has no default. Every public init or func of this package that defaulted an event source / watcher to it (CodeContext, CodeContextManager, …) takes it as a required argument with no default: a caller writes "no watch" on purpose. Update docs, README, ARCHITECTURE, Examples.
- [x] Count before and after: `git grep -n -E "FolderWatcher\(|FSEventStreamCreate"` in Sources must be 0 after.
- [x] A test with `FolderWatcher.liveSystemWatcherCount` (FolderWatch main): making a CodeContext (or the manager) with an injected watcher creates no further system watcher (the count stays as it was; 1 in a process with one host watcher).
- [ ] It is a named break for ACPAgent: send foundationmodelsacpagent-76 the exact lines for its `watcher/one` branch (the new signatures and that it passes `HostFolderWatcher.shared`). Full run, review, merge to main, ids to ACPAgent and the coordinator. #cross-repo

## Review Findings (2026-12-09 16:09)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 16 file(s) reviewed, 7 not reviewed.

> 2 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 2 file(s)

> 5 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `README.md` — no validator matches this file
> - `docs/language-servers.md` — no validator matches this file
> - `docs/multiple-repos.md` — no validator matches this file
> - `plan.md` — no validator matches this file

- [x] `Tests/FoundationModelsCodeContextTests/OneFolderWatcherTests.swift:23` `test-integrity/test-partitioning` — The new unit-target suite creates a real system watcher, `FolderWatcher()`, which opens a live FSEvents stream on the host OS. That is a real external service, so this is an integration-style test in the unit target. Its own doc comment says no other unit test makes a system watcher, and the existing real-FSEvents coverage lives in IntegrationTests (`RealFSEventsWatcherTests`). Running it on every local test run and in every TDD cycle breaks the unit/integration split. Move OneFolderWatcherTests into the IntegrationTests package, where the real FSEvents watcher belongs, and run it with `swift test --package-path IntegrationTests`. Alternatively, have the unit test inject a fake `FolderWatcher` seam instead of creating a real one, so that the count check runs without an OS service.
