---
assignees:
- claude-code
depends_on:
- 01M9E5V4CVPEB4JQCT4TW8ZB5Y
position_column: todo
position_ordinal: 8b80
title: 'One shared FolderWatcher: remove `FSEventsFileEventSource.sharedWatcher`; the watcher is required (FolderWatch 056040f)'
---
Coordinator (swissarmyhammer-f0, 2026-12-09), the user's decision: ONE shared FolderWatcher per app process. `FSEventsFileEventSource.sharedWatcher` (Sources/FoundationModelsCodeContext/Index/Watcher.swift:787) is this package's OWN `FolderWatcher()`, a fifth FSEvents stream beside the host's. No package but the host makes a `FolderWatcher`; the host passes `HostFolderWatcher.shared`; a test gives its own.

Before (git grep, 2026-12-09): one FolderWatcher made in Sources (`Watcher.swift:787 sharedWatcher = FolderWatcher()`); defaults that reach it: `Watcher.swift:795 init(watcher: FolderWatcher = FSEventsFileEventSource.sharedWatcher)`, and the `FSEventsFileEventSource()` defaults documented at CodeContext.swift:1478 and CodeContextManager.swift:500 (check each public init/func that defaults an event source). Tests: IntegrationTests RealFSEventsWatcherTests.swift:108 `FolderWatcher()`; FSEventsFileEventSourceTests.swift:38 with a fake service.

- [ ] Move FolderWatch from 1d926be to main 056040f (agentviewkit-0b released it): `swift package update FolderWatch` (root and IntegrationTests) only.
- [ ] Remove `sharedWatcher`. `FSEventsFileEventSource.init(watcher:)` has no default. Every public init or func of this package that defaulted an event source / watcher to it (CodeContext, CodeContextManager, …) takes it as a required argument with no default: a caller writes "no watch" on purpose. Update docs, README, ARCHITECTURE, Examples.
- [ ] Count before and after: `git grep -n -E "FolderWatcher\(|FSEventStreamCreate"` in Sources must be 0 after.
- [ ] A test with `FolderWatcher.liveSystemWatcherCount` (FolderWatch main): making a CodeContext (or the manager) with an injected watcher creates no further system watcher (the count stays as it was; 1 in a process with one host watcher).
- [ ] It is a named break for ACPAgent: send foundationmodelsacpagent-76 the exact lines for its `watcher/one` branch (the new signatures and that it passes `HostFolderWatcher.shared`). Full run, review, merge to main, ids to ACPAgent and the coordinator. #cross-repo