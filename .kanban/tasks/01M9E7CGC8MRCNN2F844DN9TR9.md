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
depends_on:
- 01M9E5V4CVPEB4JQCT4TW8ZB5Y
position_column: doing
position_ordinal: '8580'
title: 'One shared FolderWatcher: remove `FSEventsFileEventSource.sharedWatcher`; the watcher is required (FolderWatch 056040f)'
---
Coordinator (swissarmyhammer-f0, 2026-12-09), the user's decision: ONE shared FolderWatcher per app process. `FSEventsFileEventSource.sharedWatcher` (Sources/FoundationModelsCodeContext/Index/Watcher.swift:787) is this package's OWN `FolderWatcher()`, a fifth FSEvents stream beside the host's. No package but the host makes a `FolderWatcher`; the host passes `HostFolderWatcher.shared`; a test gives its own.

Before (git grep, 2026-12-09): one FolderWatcher made in Sources (`Watcher.swift:787 sharedWatcher = FolderWatcher()`); defaults that reach it: `Watcher.swift:795 init(watcher: FolderWatcher = FSEventsFileEventSource.sharedWatcher)`, and the `FSEventsFileEventSource()` defaults documented at CodeContext.swift:1478 and CodeContextManager.swift:500 (check each public init/func that defaults an event source). Tests: IntegrationTests RealFSEventsWatcherTests.swift:108 `FolderWatcher()`; FSEventsFileEventSourceTests.swift:38 with a fake service.

- [x] Move FolderWatch from 1d926be to main 056040f (agentviewkit-0b released it): `swift package update FolderWatch` (root and IntegrationTests) only.
- [x] Remove `sharedWatcher`. `FSEventsFileEventSource.init(watcher:)` has no default. Every public init or func of this package that defaulted an event source / watcher to it (CodeContext, CodeContextManager, …) takes it as a required argument with no default: a caller writes "no watch" on purpose. Update docs, README, ARCHITECTURE, Examples.
- [x] Count before and after: `git grep -n -E "FolderWatcher\(|FSEventStreamCreate"` in Sources must be 0 after.
- [x] A test with `FolderWatcher.liveSystemWatcherCount` (FolderWatch main): making a CodeContext (or the manager) with an injected watcher creates no further system watcher (the count stays as it was; 1 in a process with one host watcher).
- [ ] It is a named break for ACPAgent: send foundationmodelsacpagent-76 the exact lines for its `watcher/one` branch (the new signatures and that it passes `HostFolderWatcher.shared`). Full run, review, merge to main, ids to ACPAgent and the coordinator. #cross-repo