---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9eh2yg002h2g72jpvga3jj4
  text: |-
    Research (implement):
    - Doors: `CodeContextGraph.execute/subscribe` pass `CodeContextGraphContext()` (only `warnings`). The gate (`GraphQLGate.check`, refusesUnknownCaller) already denies a mutation with no viewer, no ToolContext and no child run, so a mutation that reaches a resolver with `viewer == nil` is a model run (root or child). Extras `GraphQLTool` (the model's `graphql` tool) calls `endpoint.execute(..., viewer: nil)`.
    - Model tool path: `start lsp` is `exposure: .graphQL`; `OperationTool.call(arguments:)` resolves only the model view, so a model's `code_index` call gets GRAPHQL_ONLY_OPERATION. Only a host's `perform(_:)` (full view) could still run `StartLspOperation.execute(in:)`; it is treated as a model start (no install).
    - Install path: `LspSupervisor.spawnAndRegister` -> `triggerAutoInstallIfNeeded` (policy `autoInstall.isEnabled` + spec.installer + daemon `.notFound`). A server that a model's start left `.notFound` is managed and not stopped, so a later start skips it in `spawnAndRegister`; a person's start must therefore trigger the install for managed `.notFound` entries with no install task yet, not only for the newly spawned ones.
    - `ServerInstaller.install` dedupes per command (at most once per supervisor), so a repeated person start does not run a failed installer again.
    - The answer channel: `extensions.warnings` (`ResponseWarnings` of `CodeContextGraphContext`) already exists: "the call did its work in a different way than the agent asked". It needs no schema change, so the golden SDL stays byte-identical. The data still lists the server by `command` with `state: NOT_FOUND`.
    - ACPAgent (main 70470b15) passes `autoInstall: settings.autoInstall` to `CodeContext(...)` (CodeContextLease.swift:250-254) and `CodeContextManager(...)` (:275-278), and `LspAutoInstall(isEnabled: options.autoInstall, ...)` (ToolCatalog.swift:1003); it never calls `startLanguageServers()`.
  timestamp: 2026-12-09T23:09:16.160133+00:00
- actor: claude-code
  id: 01m9ej07nh3svqg3zey2j2rqt1
  text: |-
    Named break for ACPAgent (foundationmodelsacpagent-76): the public signatures, before (main b035334) -> after (branch model-start-no-install).

    1. `LspAutoInstall.init` — Sources/FoundationModelsCodeContext/LSP/ServerInstaller.swift:179 -> :181
       before: `public init(isEnabled: Bool = true, timeout: Duration = defaultTimeout, failureBackoff: Duration = defaultFailureBackoff, failureRecordDirectory: URL? = defaultFailureRecordDirectory)`
       after:  `public init(isEnabled: Bool, timeout: Duration = defaultTimeout, failureBackoff: Duration = defaultFailureBackoff, failureRecordDirectory: URL? = defaultFailureRecordDirectory)`
       ACPAgent ToolCatalog.swift:1003 already passes `isEnabled: options.autoInstall`: no change needed there.

    2. `CodeContext.init` (public, Connection == ProcessLanguageServerConnection) — Sources/FoundationModelsCodeContext/CodeContext.swift:1495 -> :1506
       before: `public init(rootDirectory: URL, embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)?, indexDirectory: URL? = nil) async throws`
       after:  `public init(rootDirectory: URL, embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall, eventSource: (any FileEventSource)?, indexDirectory: URL? = nil) async throws`
       ACPAgent CodeContextLease.swift:250-254 already passes `autoInstall: settings.autoInstall`: no change needed.

    3. `CodeContextManager.init` (public) — Sources/FoundationModelsCodeContext/CodeContextManager.swift:509 (unchanged line)
       before: `public init(embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)?, indexDirectory: (@Sendable (URL) -> URL)? = nil) async`
       after:  `public init(embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall, eventSource: (any FileEventSource)?, indexDirectory: (@Sendable (URL) -> URL)? = nil) async`
       ACPAgent CodeContextLease.swift:275-278 already passes `autoInstall: settings.autoInstall`: no change needed.

    4. `CodeContext.startLanguageServers` — CodeContext.swift:717 -> :726
       before: `@discardableResult public func startLanguageServers() async throws -> [ServerStatus]`
       after:  `@discardableResult public func startLanguageServers(by starter: LanguageServerStarter) async throws -> [ServerStatus]`
       new:    `public enum LanguageServerStarter: Sendable, Equatable { case person, model }` — Sources/FoundationModelsCodeContext/LSP/LanguageServerStarter.swift:9
       ACPAgent main (70470b15) calls no `startLanguageServers()`: no change needed.

    Internal (no ACPAgent impact): `CodeContext.init(... autoInstall: LspAutoInstall ...)` (CodeContext.swift:267), `CodeContextManager.init(... autoInstall: LspAutoInstall ...)` (CodeContextManager.swift:154), `LspSupervisor.init(... autoInstall: LspAutoInstall ...)` and `LspSupervisor.production(workspaceRoot:clock:autoInstall:)`, `ServerInstaller.init(policy:runner:now:)` all lose the `LspAutoInstall()` default; `LspSupervisor.start()` -> `start(installingMissingServers:)`; `startForTesting(specs:)` -> `startForTesting(specs:installingMissingServers:)`; `CodeContextOperating.startLanguageServers(by:)`; `StartLspOperation.run(by:on:)`.

    Behavior for ACPAgent: the app's session start keeps installing under `settings.autoInstall`. Through the `codeContext` endpoint a call with a viewer is a person's start (installs when the setting is on), a call with no viewer (the model's `graphql` tool, root or child run) is a model's start (never installs; `extensions.warnings` item with code `LANGUAGE_SERVER_NOT_INSTALLED` names each missing server). The schema SDL is unchanged (golden byte-identical). The coordinator's note stands: builtin.config.yaml:202 `autoInstall: true` remains the person's default; that choice is ACPAgent's.
  timestamp: 2026-12-09T23:25:15.825591+00:00
- actor: claude-code
  id: 01m9ej5h7en0tne8ss72hby6rb
  text: |-
    Implementation landed (not committed, branch model-start-no-install).
    - New public `LanguageServerStarter { person, model }` (LSP/LanguageServerStarter.swift) with the correction text and the warning code `LANGUAGE_SERVER_NOT_INSTALLED`. The correction names no install command, so that a model cannot run the installer through a shell tool.
    - `CodeContextGraphContext(viewer:)`: viewer -> `.person`, none -> `.model`; `execute` and `subscribe` both build it. The `startLanguageServers` resolver runs `StartLspOperation.run(by:on:)` and, after a model's start, adds one `extensions.warnings` item for each `.notFound` server. The schema SDL is unchanged (golden byte-identical, additive by construction).
    - `LspSupervisor.start(installingMissingServers:)`: the spawn round no longer installs. After the round, a start that may install calls `installMissingServers()` for each managed, not stopped entry with no install task. So a person's start also installs a server that a model's start left `.notFound`. `triggerAutoInstallIfNeeded` now guards `acceptsNewDaemons` and that the entry still holds the same daemon before it stores the task. Without that guard, a shutdown during its awaits could let an install restart a stopped daemon.
    - `CodeContext.start()` = host session start (`installingMissingServers: true`, still under the policy); `startLanguageServers(by:)`.
    - Tool path: a model's `code_index` `call(arguments:)` of `start lsp` is refused (GRAPHQL_ONLY_OPERATION, test proves 0 installs). Only a host's `perform(_:)` runs it, and it runs as `.model`. Its answer is now `StartLspAnswer { servers, corrections }`.
    - Dead end: I first assumed the model view of `code_index` still held `start lsp`, because `CodeIndexToolTests` reaches it. Those tests call `perform` (the full view), not `call`.
    - Defaults removed; every caller updated. The unit tests that relied on the enabled default now state `LspAutoInstall(isEnabled: false)`. `withLiveContext` (IntegrationSupport) and both examples state `isEnabled: true`, which keeps their old behavior. README, docs/language-servers.md, docs/tools.md and ARCHITECTURE.md ("Who may cause an install of a language server") are updated.
    - Remaining subtask (full run/review/merge/ids to the coordinator) belongs to the later pipeline steps.
  timestamp: 2026-12-09T23:28:09.454607+00:00
- actor: claude-code
  id: 01m9ej5mnfhfjn7j5n8z77vx29
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build swift test` 1385 tests in 119 suites passed (only the allowed mlx-swift_Cmlx "missing creator" warning); `swift build` (examples) and `swift build --build-tests --package-path IntegrationTests` clean. 35 files: new Sources/FoundationModelsCodeContext/LSP/LanguageServerStarter.swift, Tests/FoundationModelsCodeContextTests/LanguageServerInstallGateTests.swift (12 tests); modified CodeContext.swift, CodeContextManager.swift, GraphQL/CodeContextGraph.swift, GraphQL/CodeContextGraphResolver+Management.swift, GraphQL/CodeContextGraphSchema.swift, LSP/LspSupervisor.swift, LSP/ServerInstaller.swift, Tools/CodeContextOperating.swift, Tools/Index/StartLspOperation.swift, 16 test files, 2 IntegrationTests files, 2 examples, README.md, ARCHITECTURE.md, docs/language-servers.md, docs/tools.md
    - next: /review; then the full run, merge, and ids to the coordinator and foundationmodelsacpagent-76 (ACPAgent needs no source change; see the signature comment)
  timestamp: 2026-12-09T23:28:12.975989+00:00
- actor: claude-code
  id: 01m9ejww5ja9y94a4v55c1vggc
  text: |-
    Rework to the REVISED card (implement, 2nd pass; still uncommitted on branch model-start-no-install).
    - Reverted to main b035334 (byte-identical): GraphQL/CodeContextGraph.swift, GraphQL/CodeContextGraphResolver+Management.swift, GraphQL/CodeContextGraphSchema.swift, Tools/CodeContextOperating.swift, Tools/Index/StartLspOperation.swift, docs/tools.md, and the tests that only followed the dropped API (CodeIndexToolTests, CodeContextStartTests, MetricsTests, Support/StopSpyOperating). Deleted LSP/LanguageServerStarter.swift. No caller kind, no LANGUAGE_SERVER_NOT_INSTALLED warning, no `{servers, corrections}`, no new refusal: `git diff b035334` touches no GraphQL or tool file.
    - LspSupervisor.swift restored from base, then only: no `autoInstall` default (init, `production`), and the race fix. `start()` / `startForTesting(specs:)` are the base signatures again; the install trigger is back inside the spawn round, as on main.
    - Race fix as it stands now: `triggerAutoInstallIfNeeded` checks `acceptsNewDaemons` and that the entry still holds the same daemon, after its awaits and before it stores the install task. On main, a shutdown that began during those awaits waits for the round, but the round still started the install task, so the installer (a package manager) ran after the shutdown began. Test seam `setInstallTriggerHookForTesting(_:)` (same pattern as `setDaemonConstructedHookForTesting`) holds the trigger at that point. Test `LspSupervisorShutdownDuringStartTests.aShutdownThatBeginsDuringTheInstallTriggerOfAStartStartsNoInstall`: RED without the guard (runner called once), GREEN with it.
    - LanguageServerInstallGateTests rewritten: callers sessionStart / person (viewer) / rootModelRun / childRun. With the setting off the installer runs 0 times for each; with it on it runs once for each (so a model's start installs exactly as a person's).
    - Docs: ARCHITECTURE.md section "The install of a missing language server", docs/language-servers.md "Who may cause an install", README and the CodeContext example now say the person's setting governs each install for each caller. No text says a model cannot install.

    Public signature changes for ACPAgent (before = main b035334, after = this branch). These are the only public changes:
    1. `LspAutoInstall.init`: Sources/FoundationModelsCodeContext/LSP/ServerInstaller.swift:179 -> :181
       before: `public init(isEnabled: Bool = true, timeout: Duration = defaultTimeout, failureBackoff: Duration = defaultFailureBackoff, failureRecordDirectory: URL? = defaultFailureRecordDirectory)`
       after:  `public init(isEnabled: Bool, timeout: Duration = defaultTimeout, failureBackoff: Duration = defaultFailureBackoff, failureRecordDirectory: URL? = defaultFailureRecordDirectory)`
    2. `CodeContext.init` (Connection == ProcessLanguageServerConnection): Sources/FoundationModelsCodeContext/CodeContext.swift:1495 (unchanged line)
       before: `public init(rootDirectory: URL, embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)?, indexDirectory: URL? = nil) async throws`
       after:  `public init(rootDirectory: URL, embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall, eventSource: (any FileEventSource)?, indexDirectory: URL? = nil) async throws`
    3. `CodeContextManager.init` (Connection == ProcessLanguageServerConnection): Sources/FoundationModelsCodeContext/CodeContextManager.swift:509 (unchanged line)
       before: `public init(embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall = LspAutoInstall(), eventSource: (any FileEventSource)?, indexDirectory: (@Sendable (URL) -> URL)? = nil) async`
       after:  `public init(embedder: PooledEmbedding?, selection: @escaping SelectionFactory, autoInstall: LspAutoInstall, eventSource: (any FileEventSource)?, indexDirectory: (@Sendable (URL) -> URL)? = nil) async`
    `CodeContext.startLanguageServers()` is unchanged from main (CodeContext.swift:717), and `LanguageServerStarter` no longer exists. ACPAgent already passes `isEnabled: options.autoInstall` (ToolCatalog.swift:1003) and `autoInstall: settings.autoInstall` (CodeContextLease.swift:250-254, :275-278), so it needs no source change.
    Internal only (no ACPAgent impact): the `autoInstall:` default is removed from the internal `CodeContext.init` (CodeContext.swift:266), `CodeContextManager.init` (:154), `LspSupervisor.init`, `LspSupervisor.production`, and `ServerInstaller.init(policy:)`. New internal test seam `LspSupervisor.setInstallTriggerHookForTesting(_:)`.
  timestamp: 2026-12-09T23:40:54.322716+00:00
- actor: claude-code
  id: 01m9ejx0vkn2j3vn933s7rp3rn
  text: |-
    ### implement — changed
    - evidence: `/tmp/sah-build swift test`: 1376 tests in 119 suites passed. `swift build` (examples) and `swift build --build-tests --package-path IntegrationTests` are clean. The only warning in each run is the allowed mlx-swift_Cmlx "missing creator" one. The race test went RED (installer called once) before the guard and GREEN after it. Files changed relative to b035334: Sources/FoundationModelsCodeContext/{CodeContext.swift, CodeContextManager.swift, LSP/LspSupervisor.swift, LSP/ServerInstaller.swift}; Tests/FoundationModelsCodeContextTests/{LanguageServerInstallGateTests.swift (new), LspSupervisorShutdownDuringStartTests.swift, LspSupervisorTests.swift, LspSupervisorGivingUpTests.swift, LiveOpsExtendedTests.swift, InstallFailureRecordTests.swift, ServerInstallerTests.swift, CodeContextE2ETests.swift, CodeContextManagerTests.swift, ManagerQueriesTests.swift, CodeContextRootDirectoryPublicVisibilityTests.swift, DiagnosticsReportPublicVisibilityTests.swift, Support/LspAutoInstall+Testing.swift}; IntegrationTests/.../{IntegrationSupport.swift, LanguageServerGrandchildTests.swift}; Examples/{CodeContextExample,ManagerExample}/main.swift; README.md; ARCHITECTURE.md; docs/language-servers.md. Removed: LSP/LanguageServerStarter.swift.
    - next: /review; then the full run, merge, and the ids to the coordinator and foundationmodelsacpagent-76
  timestamp: 2026-12-09T23:40:59.123235+00:00
- actor: claude-code
  id: 01m9ek4pq1wk6b25nrjv9wwamc
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test — 1376 tests in 119 suites passed, 0 failed, 0 skipped; swift test --package-path IntegrationTests (venv PATH) — 25 tests in 18 suites passed, 0 skipped; swift build (Examples) exit 0; swift format lint -s -r Sources Tests IntegrationTests Examples Package.swift clean (no output). Only warning in every run is the CLAUDE.md-allowed mlx-swift_Cmlx "missing creator".
    - next: review/commit
  timestamp: 2026-12-09T23:45:10.881867+00:00
- actor: claude-code
  id: 01m9ekarcc663n43e3yp8gqfjd
  text: |-
    ### review — findings
    - evidence: `review sha HEAD~1..HEAD` (b0d6453): 1 finding (1 confirmed, 1 refuted, 21 files attempted, 0 failed) — Tests/FoundationModelsCodeContextTests/LspSupervisorShutdownDuringStartTests.swift:166 `reuse/reuse` (missing-server ServerSpec fixture duplicated with LanguageServerInstallGateTests.missingServerSpecs). Scope check vs main b035334 (D100 (a)): `git diff b035334..HEAD` touches only CodeContext.swift, CodeContextManager.swift, LSP/LspSupervisor.swift, LSP/ServerInstaller.swift in Sources; no GraphQL or Tools file, no caller kind, no new refusal; a model's start is not narrowed. Race fix: the guard `acceptsNewDaemons, managedDaemons[spec.command]?.daemon === daemon` runs on the actor after the last await and before storing installTask, so no install starts after shutdown began; no new lock or wait (no deadlock); the hook is a private, nil-by-default `installTriggerHookForTesting` set only through `setInstallTriggerHookForTesting`, the same pattern as `daemonConstructedHookForTesting`.
    - next: /implement the open finding (one shared missing-server spec helper in test Support), then commit and re-review
  timestamp: 2026-12-09T23:48:29.196040+00:00
- actor: claude-code
  id: 01m9ekb3mdsp5dhke89j8pyh2w
  text: |-
    ### finish iteration 1 — findings
    - implement: changed — autoInstall required, isEnabled no default, shutdown/install race fix (first draft with a model/person difference was reworked before commit per the revised ruling)
    - test: green — swift test 1376/119; IntegrationTests 25/18, 0 skipped; examples build; lint clean
    - commit: b0d6453 (branch model-start-no-install)
    - review: findings — Tests/FoundationModelsCodeContextTests/LspSupervisorShutdownDuringStartTests.swift:166 (missing-server spec fixture duplicated)
    - review confirmed: no narrowing of a model's start vs main b035334; race fix sound, test seam test-only.
  timestamp: 2026-12-09T23:48:40.717305+00:00
- actor: claude-code
  id: 01m9ekm7x0s3m6tdj7rg858v05
  text: 'Finding (reuse/reuse, LspSupervisorShutdownDuringStartTests.swift:166) worked. New Tests/FoundationModelsCodeContextTests/Support/ServerSpec+MissingServer.swift: `ServerSpec.missingServer(command:languageIDs:installerArguments:)` (languageIDs default ["fake"], installerArguments default []) and `ServerSpec.alwaysPresentInstallerTool = "true"`. A static on `ServerSpec` rather than a top-level `missingServerSpec(...)` func, because the swift/immutability rule says a function belongs to a type. Four copies of the recipe (installHint "install <command> by hand", installer tool `true`) now call it: LspSupervisorShutdownDuringStartTests (private `missingServerSpec()` deleted; the test passes a fresh UUID command), LanguageServerInstallGateTests.missingServerSpecs (languageIDs ["rust"]), CodeContextStartTests.serverSpecs(searching:missingCommand:), and InstallFailureRecordTests.serverSpec(command:arguments:) (kept as a thin wrapper for its default installer arguments, which 13 call sites rely on). The two private `alwaysPresentInstallerTool` constants (InstallGate, CodeContextStart) are removed. No Tests file has its own copy of the recipe now. Tests only: no Sources change.'
  timestamp: 2026-12-09T23:53:40.000662+00:00
- actor: claude-code
  id: 01m9ekmabbf3080nvzhx58tjvn
  text: |-
    ### implement — changed
    - evidence: 5 files — Tests/FoundationModelsCodeContextTests/Support/ServerSpec+MissingServer.swift (new), LspSupervisorShutdownDuringStartTests.swift, LanguageServerInstallGateTests.swift, CodeContextStartTests.swift, InstallFailureRecordTests.swift. `/tmp/sah-build swift test --filter 'LspSupervisorShutdownDuringStart|LanguageServerInstallGate'`: 5 tests in 2 suites passed. `/tmp/sah-build swift test`: 1376 tests in 119 suites passed, 0 failed, 0 skipped; only warning is the allowed mlx-swift_Cmlx "missing creator". `swift format lint -s -r Tests`: clean. Finding flipped to [x].
    - next: /review (re-review), then commit
  timestamp: 2026-12-09T23:53:42.507265+00:00
- actor: claude-code
  id: 01m9ekmnadtwxq3v4nsce67wrs
  text: |-
    ### test — green
    - evidence: /tmp/sah-build swift test 1376/119 passed, 0 skipped (implement step's full run on this tree); swift format lint clean. IntegrationTests not re-run: test-only change in the unit target; 25/25, 0 skipped on b0d6453 with the same Sources.
    - next: commit, review HEAD~1..HEAD
  timestamp: 2026-12-09T23:53:53.741462+00:00
- actor: claude-code
  id: 01m9ekqzx4m7q8h7szqk4x7efp
  text: |-
    ### review — clean
    - evidence: review sha HEAD~1..HEAD (3661be8) — 0 findings, 0 confirmed, 0 refuted; 7 attempted, 0 failed, 0 skipped; 5 files reviewed, 2 .kanban files excluded by .reviewignore. Prior finding LspSupervisorShutdownDuringStartTests.swift:166 reuse/reuse is checked and not re-raised (ServerSpec.missingServer in Tests/Support now serves the four suites).
    - next: orchestrator: full run, merge, send ids to the coordinator and foundationmodelsacpagent-76 (the card's last subtask).
  timestamp: 2026-12-09T23:55:42.884224+00:00
- actor: claude-code
  id: 01m9ekra03r0bnj0xz03sacx98
  text: |-
    ### finish iteration 2 — clean
    - implement: changed — one missing-server spec fixture (ServerSpec.missingServer)
    - test: green — swift test 1376/119, 0 skipped; lint clean; IntegrationTests not re-run (test-only; 25/25 on b0d6453)
    - commit: 3661be8 (branch model-start-no-install)
    - review: clean — 0 findings; prior :166 resolved
    - merge: to main now.
  timestamp: 2026-12-09T23:55:53.219734+00:00
position_column: done
position_ordinal: ffad80
title: '`autoInstall` is required (no default that installs); a model''s and a person''s language-server start behave the same'
---
REVISED 2026-12-09 17:30 by the coordinator (/tmp/sah-shared/model-change-rule.md): the ruling "a model's start never installs" is WITHDRAWN. It was against the user's standing decision D100 (a) (TestudoApp/features/decisions.md:106: "The agent can do everything: each thing that the user can do in the UI, the agent can also do with a tool"). The install is governed by the person's setting `tools.codeContext.autoInstall` (the user's control; ACPAgent passes it, Tools/CodeContextLease.swift:254). A branch that closes a write of a model that worked yesterday does NOT merge.

KEEP (closes a real fault: a host that forgets the setting must not install):
- [x] `LspAutoInstall.init(isEnabled:)` (LSP/ServerInstaller.swift) has no default; `autoInstall:` has no default on CodeContext.init, CodeContextManager.init, LspSupervisor.init. Every caller states it (unit tests that never meant to install: `isEnabled: false`; live integration setup and examples: `isEnabled: true`).
- [x] The race fix found during the first implement: an install cannot start after a shutdown has begun (a real fault). Keep it with its test.

DROP (narrows what a model could do yesterday):
- [x] Remove the caller-kind threading and every difference between a model's start and a person's start: a model's start installs exactly as a person's does, under the setting. Remove the LANGUAGE_SERVER_NOT_INSTALLED warning path, the `{servers, corrections}` result shape of `start lsp`, and `startLanguageServers(by:)` (back to the earlier public API) unless a piece is needed by the KEEP items. The `start lsp` model tool path stays as it was on main (its exposure is .graphQL since ^yye7mrt; do not add a new refusal).
- [x] Docs: no "who may cause an install" section that says a model cannot; say the person's setting governs it.

- [x] Tests: the installer is called 0 times when the host's setting is off, for any caller; it is called when on; the race test.
- [ ] Full run, review, merge, ids to the coordinator and foundationmodelsacpagent-76 (the only break for it: the required `autoInstall:`, which it already passes). #cross-repo #security

## Review Findings (2026-12-09 17:45)

> Scope: `review sha HEAD~1..HEAD` — reviewed the diffs only — lines this change added or modified. 21 file(s) reviewed, 7 not reviewed.

> 4 file(s) not reviewed — excluded by an ignore rule:
> - `.kanban/ (from .reviewignore)` — 4 file(s)

> 3 file(s) not reviewed — no validator matched:
> - `ARCHITECTURE.md` — no validator matches this file
> - `README.md` — no validator matches this file
> - `docs/language-servers.md` — no validator matches this file

- [x] `Tests/FoundationModelsCodeContextTests/LspSupervisorShutdownDuringStartTests.swift:166` `reuse/reuse` — `missingServerSpec()` rebuilds a missing-server `ServerSpec` (unique command, `installHint` "install … by hand", installer tool `true`) that the same change already builds in `LanguageServerInstallGateTests.missingServerSpecs`. Two new copies of one fixture recipe in the same change will drift apart when the fixture changes. Move one shared helper that takes the command (and optionally the language IDs) into a common test support location, and have both suites call it. The shutdown test can then call `missingServerSpec(command:)` with a fresh UUID command.
