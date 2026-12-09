import Foundation
import Logging

/// One managed daemon's command name paired with its current lifecycle state, as reported by
/// `LspSupervisor.status()`.
///
/// Ports `swissarmyhammer-lsp`'s `DaemonStatus`. `state` already carries the daemon's pid
/// (`.running(pid:)`) and consecutive-failure count (`.failed(reason:attempts:)`), so this type
/// adds no further fields beyond the command identifying which managed daemon the state belongs to.
public struct ServerStatus: Sendable, Equatable, Codable, Identifiable {
    /// The server executable this status describes, matching the owning daemon's `ServerSpec.command`.
    public let command: String

    /// The daemon's lifecycle state at the moment `status()` was called.
    public let state: LSPDaemonState

    /// Conforms `ServerStatus` to `Identifiable` for direct use in SwiftUI's `ForEach(state.servers) { ... }`
    /// (see plan.md's "Goal" example) — `command` is already the supervisor's own uniqueness key (one
    /// daemon per unique server command), so it needs no separate synthesized identifier.
    public var id: String { command }

    /// Creates a server status snapshot.
    /// - Parameters:
    ///   - command: The server executable this status describes.
    ///   - state: The daemon's lifecycle state at the moment of the snapshot.
    public init(command: String, state: LSPDaemonState) {
        self.command = command
        self.state = state
    }
}

/// Manages the fleet of `LSPDaemon`s for one workspace: project detection, one daemon per unique
/// server command, a periodic per-daemon health loop, and coordinated shutdown.
///
/// Ports `swissarmyhammer-lsp`'s `LspSupervisorManager`, minus leader election — out of scope for
/// this Swift port (see plan.md's LSP subsystem). `start()` runs
/// `ProjectDetection.detectProjects(rootDirectory:)` against the workspace root, collects
/// `ServerSpec`s deduped by command via `ProjectDetection.serverSpecs(for:)`, and spawns one
/// `LSPDaemon<Connection>` per spec not already managed or stopped, all sharing this supervisor's
/// `connectionFactory` and `clock` and all bound to the same workspace root as `rootUri`. Every
/// newly started daemon also gets its own repeating health-check task, paced by that daemon's own
/// `ServerSpec.healthCheckInterval`, that calls `healthCheck()` and — mirroring
/// `swissarmyhammer-lsp`'s `should_attempt_restart` — attempts `restartWithBackoff()` only when the
/// daemon lands in `.failed` afterward (never `.notFound`, `.notStarted`, or `.shuttingDown`).
actor LspSupervisor<Connection: LanguageServerConnection> {
    /// One daemon this supervisor owns, alongside the spec it was built from, its running
    /// health-check task, and its in-flight auto-install task (if any).
    private struct ManagedDaemon {
        /// The daemon this entry manages.
        let daemon: LSPDaemon<Connection>

        /// The spec this daemon was built from, supplying the health loop's pacing interval.
        let spec: ServerSpec

        /// The daemon's repeating health-check task, cancelled by `shutdown()`.
        var healthLoopTask: Task<Void, Never>?

        /// The one-shot auto-install task started by `triggerAutoInstallIfNeeded(spec:daemon:)`
        /// for a daemon that landed in `.notFound` on its initial spawn, if any. Cancelled and
        /// awaited by `shutdown()`, mirroring `healthLoopTask`.
        var installTask: Task<Void, Never>?
    }

    /// The workspace root passed to project detection and every daemon's `rootUri`.
    private let workspaceRoot: URL

    /// The clock every managed daemon and this supervisor's health loops sleep against.
    private let clock: any Clock<Duration>

    /// Spawns a fresh connection for every daemon this supervisor creates.
    private let connectionFactory: ConnectionFactory<Connection>

    /// The opt-out policy gating whether a `.notFound` daemon's binary is ever auto-installed —
    /// see `triggerAutoInstallIfNeeded(spec:daemon:)`.
    private let autoInstall: LspAutoInstall

    /// Runs a spec's machine-actionable installer on this supervisor's behalf, subject to
    /// `autoInstall`. Owned (not injected as a whole object) so every managed daemon's install
    /// attempts share one instance's at-most-once-per-command dedupe.
    private let installer: ServerInstaller

    /// Goes to each daemon this supervisor creates, which records its restarts in it.
    private let metrics: CodeContextMetrics

    /// Gives the server specs of the projects that `start()` detects.
    private let serverSpecs: ServerSpecsForProjects

    /// Every daemon this supervisor manages, keyed by `ServerSpec.command`.
    private var managedDaemons: [String: ManagedDaemon] = [:]

    /// Test-only hook invoked once per `LSPDaemon` this supervisor constructs in
    /// `spawnDaemons(for:)`, right after construction and before that daemon's own `start()` is
    /// attempted — regardless of whether the `$PATH` lookup inside `start()` ultimately succeeds.
    ///
    /// Test-only seam, mirroring `LSPDaemon`'s `setShutdownGrace`: lets a test count or otherwise
    /// observe daemon-construction attempts (e.g. to verify `start()`'s coalescing under genuinely
    /// concurrent callers) without depending on a real, installed language-server binary — unlike
    /// `connectionFactory`, which `LSPDaemon.start()` only calls once its `$PATH` lookup succeeds.
    private var daemonConstructedHookForTesting: (@Sendable (ServerSpec) -> Void)?

    /// Test-only hook that `triggerAutoInstallIfNeeded(spec:daemon:)` awaits after it marks a
    /// `.notFound` daemon `.installing` and before it starts the install task.
    ///
    /// Test-only seam, like `daemonConstructedHookForTesting`: a test holds the trigger at this
    /// suspension point to begin a `shutdown()` there, which no other seam can reach.
    private var installTriggerHookForTesting: (@Sendable () async -> Void)?

    /// The in-flight `start()` spawn round, if one is running.
    ///
    /// `start()`'s body reads `managedDaemons` to compute which specs are new, then suspends for
    /// the whole concurrent spawn (`await spawnDaemons(for:)`) before writing the results back.
    /// Without coalescing, two overlapping `start()` calls would both read the same
    /// not-yet-updated `managedDaemons`, both decide the same command is "new", and both spawn a
    /// daemon for it — the second write would silently orphan the first daemon (and its
    /// never-cancelled health-loop task). Routing every call through this single in-flight task
    /// makes concurrent `start()` calls await the same spawn round instead of racing.
    ///
    /// The spawn round sets this property to `nil` itself when it ends (see `performStart()`).
    /// Thus a `start()` that comes after a `shutdown()` cancelled the round makes a new round,
    /// and does not wait for the cancelled round only.
    private var inFlightStart: Task<Void, Error>?

    /// Whether a `shutdown()` stopped this supervisor, and whether that shutdown runs now.
    private enum StopState {
        /// No `shutdown()` came after the last `start()`. A spawn round registers its daemons.
        case notStopped

        /// A `shutdown()` runs. The payload is its task: a second `shutdown()` and each
        /// `start()` wait for this task.
        case stopping(Task<Void, Never>)

        /// A `shutdown()` is complete and no `start()` came after it.
        case stopped
    }

    /// The stop state. `shutdown()` sets `.stopping`, and the end of the shutdown sets
    /// `.stopped`. `start()` sets `.notStopped` again.
    ///
    /// A spawn round reads this state on the actor immediately before it registers each new
    /// daemon, with no suspension point between the check and the registration. When the state
    /// is not `.notStopped`, the round shuts the new daemon down and does not register it. Thus
    /// a spawn round that ends after a `shutdown()` began cannot leave a running daemon or a
    /// health loop that no entry owns.
    private var stopState = StopState.notStopped

    /// Whether a spawn round may register a new daemon now: no `shutdown()` came after the
    /// last `start()`.
    private var acceptsNewDaemons: Bool {
        guard case .notStopped = stopState else {
            return false
        }
        return true
    }

    /// Creates a supervisor for `workspaceRoot`. No daemons are spawned until `start()` is called.
    /// - Parameters:
    ///   - workspaceRoot: The workspace root passed to project detection and every daemon's `rootUri`.
    ///   - clock: The clock every managed daemon and this supervisor's health loops sleep against.
    ///     Defaults to `ContinuousClock()`; tests inject a `ManualClock`.
    ///   - autoInstall: The policy gating whether a `.notFound` daemon's binary is ever
    ///     auto-installed. It has no default: the host states it from the person's setting.
    ///   - installRunner: The process-running seam `installer` drives. Defaults to
    ///     `ProcessInstallRunner()`; tests inject a scripted `FakeInstallRunner`.
    ///   - metrics: Goes to each daemon this supervisor creates, which records its restarts in it.
    ///     Defaults to `CodeContextMetrics()`.
    ///   - serverSpecs: Gives the server specs of the projects that `start()` detects. Defaults
    ///     to `ProjectDetection.serverSpecs(for:)`; tests give a function that changes the specs.
    ///   - connectionFactory: Spawns a fresh connection for every daemon this supervisor creates.
    init(
        workspaceRoot: URL,
        clock: any Clock<Duration> = ContinuousClock(),
        autoInstall: LspAutoInstall,
        installRunner: any InstallRunner = ProcessInstallRunner(),
        metrics: CodeContextMetrics = CodeContextMetrics(),
        serverSpecs: @escaping ServerSpecsForProjects = ProjectDetection.serverSpecs(for:),
        connectionFactory: @escaping ConnectionFactory<Connection>
    ) {
        self.workspaceRoot = workspaceRoot
        self.clock = clock
        self.autoInstall = autoInstall
        self.installer = ServerInstaller(policy: autoInstall, runner: installRunner)
        self.metrics = metrics
        self.serverSpecs = serverSpecs
        self.connectionFactory = connectionFactory
    }

    // MARK: - Lifecycle

    /// Detects projects under the workspace root and starts one daemon per unique server command
    /// not already managed.
    ///
    /// Ports `swissarmyhammer-lsp`'s `start`: runs `ProjectDetection.detectProjects`, collects
    /// `ServerSpec`s deduped by command via `serverSpecs` (by default
    /// `ProjectDetection.serverSpecs(for:)`), skips any command
    /// already managed (so a repeated `start()` call is additive, never duplicating a daemon), then
    /// builds and starts every new daemon concurrently. Each daemon's own `start()` failure (a
    /// missing binary, a failed handshake) is logged and left visible via that daemon's state
    /// (`.notFound`/`.failed`) rather than aborting the other daemons or this method. Every newly
    /// started daemon also gets a repeating health-check task, paced by its own
    /// `ServerSpec.healthCheckInterval`.
    ///
    /// A `start()` after `shutdown()` starts the stopped servers again. Each stopped command gets
    /// a new daemon, a new health-check task and, for a missing binary, a new auto-install
    /// attempt. A new project detection runs, thus a project marker that was added after the
    /// first `start()` also gets its server.
    ///
    /// Concurrent callers coalesce onto the same spawn round via `inFlightStart` rather than each
    /// independently detecting the same "new" command and racing to insert a daemon for it — see
    /// `inFlightStart`'s documentation.
    ///
    /// A `start()` during a `shutdown()` waits until the shutdown is complete, and then starts
    /// the servers again. It clears the stop state, thus its spawn round registers its daemons.
    /// - Throws: Rethrows `ProjectDetection.detectProjects(rootDirectory:)`'s errors.
    func start() async throws {
        await clearStopState()
        if let inFlightStart {
            try await inFlightStart.value
            return
        }
        let spawnRound = Task { try await self.performStart() }
        inFlightStart = spawnRound
        try await spawnRound.value
    }

    /// Waits until a `shutdown()` that runs is complete, then sets the stop state to
    /// `.notStopped`, thus a spawn round that starts after this call registers its daemons.
    private func clearStopState() async {
        while case .stopping(let shutdownRound) = stopState {
            await shutdownRound.value
        }
        stopState = .notStopped
    }

    /// Builds a `ManagedDaemon` for `spec`/`daemon`, starts its health-check loop, and stores it
    /// under `spec.command`.
    ///
    /// Shared by `performStart` (registering freshly spawned daemons) and
    /// `insertDaemonForTesting` (registering a daemon built and started independently), so the
    /// construction/assignment logic exists in exactly one place. Callers that are replacing an
    /// existing entry are responsible for cancelling its prior `healthLoopTask` first — this
    /// method only ever adds a fresh one.
    /// - Parameters:
    ///   - spec: The spec identifying the daemon by `spec.command` and supplying its health-check
    ///     interval.
    ///   - daemon: The daemon to manage.
    private func registerManagedDaemon(spec: ServerSpec, daemon: LSPDaemon<Connection>) {
        managedDaemons[spec.command] = ManagedDaemon(
            daemon: daemon,
            spec: spec,
            healthLoopTask: startHealthLoop(command: spec.command, spec: spec, daemon: daemon)
        )
    }

    /// Does the actual work of one `start()` spawn round; see `start()` for the coalescing wrapper
    /// around this.
    ///
    /// The round sets `inFlightStart` to `nil` when it ends, also when it throws.
    /// - Throws: Rethrows `ProjectDetection.detectProjects(rootDirectory:)`'s errors.
    private func performStart() async throws {
        defer { inFlightStart = nil }
        let detectedProjects = try ProjectDetection.detectProjects(rootDirectory: workspaceRoot)
        await spawnAndRegister(specs: serverSpecs(detectedProjects))
    }

    /// Spawns and registers a daemon for every spec in `specs` that is not managed or that is
    /// stopped, triggering an auto-install attempt for any that land in `.notFound`. Shared by
    /// `performStart` (specs from real project detection) and `startForTesting(specs:)` (specs
    /// supplied directly by a test).
    ///
    /// A new daemon replaces the entry of a stopped command. The old install task of that entry
    /// is cancelled first, as `insertDaemonForTesting(spec:daemon:)` does. A stopped entry has no
    /// health loop task, thus there is no health loop task to cancel.
    ///
    /// When a `shutdown()` came after the last `start()` (see `stopState`), the method shuts each
    /// new daemon down and does not register it. The check and the registration occur on the
    /// actor with no suspension point between them.
    /// - Parameter specs: The candidate specs; any whose command is managed and not stopped are
    ///   skipped.
    private func spawnAndRegister(specs: [ServerSpec]) async {
        let specsToSpawn = specs.filter { managedDaemons[$0.command].map(Self.isStopped) ?? true }
        guard !specsToSpawn.isEmpty else { return }

        for (spec, daemon) in await spawnDaemons(for: specsToSpawn) {
            guard acceptsNewDaemons else {
                await daemon.shutdown()
                continue
            }
            managedDaemons[spec.command]?.installTask?.cancel()
            registerManagedDaemon(spec: spec, daemon: daemon)
            await triggerAutoInstallIfNeeded(spec: spec, daemon: daemon)
        }
    }

    /// Whether `managed` is stopped: `shutdown()` stopped it, and no `start()` started it again.
    ///
    /// Only `shutdown()` sets `healthLoopTask` to `nil`. Each registered daemon gets a health loop
    /// task, thus a `nil` task identifies a stopped entry.
    /// - Parameter managed: The managed entry to examine.
    /// - Returns: `true` when the entry has no health loop task.
    private static func isStopped(_ managed: ManagedDaemon) -> Bool {
        managed.healthLoopTask == nil
    }

    /// Starts an auto-install attempt for `daemon` if its initial spawn attempt landed it in
    /// `.notFound`, `spec` carries a machine-actionable installer, and `autoInstall` is enabled —
    /// a no-op otherwise (including today's behavior for a disabled policy or a `nil` installer:
    /// the daemon is simply left `.notFound`, and no install task is ever created).
    ///
    /// Calls `daemon.noteInstalling()` synchronously — before this method (and therefore
    /// `performStart()`/`start()`) returns — so a caller reading `supervisor.status()` right after
    /// `start()` returns can never observe a still-settled `.notFound` daemon that is actually
    /// about to start installing (see `LSPDaemon.noteInstalling()`'s documentation). The install
    /// attempt itself then runs on an owned, unstructured background task — installs can take
    /// minutes, so this must not block `start()` — tracked as `installTask` on that daemon's
    /// managed entry and cancelled+awaited by `shutdown()`, mirroring the per-daemon health-check
    /// tasks.
    ///
    /// The method suspends before it starts the task. When a `shutdown()` began meanwhile, or a
    /// new daemon replaced this one, it starts no install: an install never starts after a
    /// shutdown began, and never restarts a daemon that the shutdown stopped.
    /// - Parameters:
    ///   - spec: The spec the daemon was spawned from.
    ///   - daemon: The freshly spawned (and already-registered) daemon to check.
    private func triggerAutoInstallIfNeeded(spec: ServerSpec, daemon: LSPDaemon<Connection>) async {
        guard autoInstall.isEnabled, spec.installer != nil else { return }
        guard await daemon.state() == .notFound else { return }

        await daemon.noteInstalling()
        await installTriggerHookForTesting?()
        guard acceptsNewDaemons, managedDaemons[spec.command]?.daemon === daemon else { return }
        managedDaemons[spec.command]?.installTask = startInstallTask(spec: spec, daemon: daemon)
    }

    /// Spawns the background task that runs one auto-install attempt for `spec` and then, on
    /// *both* success and failure, force-restarts `daemon` — the single mechanism that exits
    /// `.installing`: the restarted lookup (which also covers `spec.installer?.extraSearchDirectories`)
    /// lands `.running` if the install delivered the binary, or re-lands `.notFound` if it didn't.
    /// `ServerInstaller`'s own at-most-once-per-command guard is what prevents a re-`.notFound`
    /// daemon from ever triggering a second install for the same command.
    ///
    /// Guards `!Task.isCancelled` before calling `forceRestart()`, mirroring `startHealthLoop`'s
    /// own pre-restart cancellation check: a `shutdown()` that cancels and awaits this task before
    /// it reaches that point can never be undone by a subsequent restart. The restart has the
    /// reason `install` on the restart counter of the server.
    /// - Parameters:
    ///   - spec: The spec identifying the command to install and, on completion, to restart.
    ///   - daemon: The `.installing` daemon to restart once the install attempt completes.
    /// - Returns: The spawned task, cancelled and awaited by `shutdown()`.
    private func startInstallTask(spec: ServerSpec, daemon: LSPDaemon<Connection>) -> Task<Void, Never> {
        let installer = self.installer
        return Task {
            _ = await installer.install(spec: spec)
            guard !Task.isCancelled else { return }
            try? await daemon.forceRestart(reason: .install)
        }
    }

    /// Builds one `LSPDaemon` per spec and starts every one of them concurrently.
    ///
    /// Each daemon's `start()` failure is logged but never rethrown: a missing binary or a failed
    /// handshake for one server must not prevent the other servers in `specs` from starting, and
    /// the failure remains visible via that daemon's own state.
    /// - Parameter specs: The specs to build and start daemons for.
    /// - Returns: One `(ServerSpec, LSPDaemon<Connection>)` pair per spec, in no particular order.
    private func spawnDaemons(for specs: [ServerSpec]) async -> [(ServerSpec, LSPDaemon<Connection>)] {
        let root = workspaceRoot
        let daemonClock = clock
        let factory = connectionFactory
        let daemonMetrics = metrics
        let constructedHook = daemonConstructedHookForTesting

        return await withTaskGroup(of: (ServerSpec, LSPDaemon<Connection>).self) { group in
            for spec in specs {
                group.addTask {
                    let daemon = LSPDaemon<Connection>(
                        spec: spec,
                        workspaceRoot: root,
                        clock: daemonClock,
                        metrics: daemonMetrics,
                        connectionFactory: factory
                    )
                    constructedHook?(spec)
                    do {
                        try await daemon.start()
                    } catch {
                        Log.lsp.warning(
                            "the language server daemon did not start",
                            metadata: Log.serverFailureMetadata(server: spec.command, error: error)
                        )
                    }
                    return (spec, daemon)
                }
            }
            var results: [(ServerSpec, LSPDaemon<Connection>)] = []
            for await result in group {
                results.append(result)
            }
            return results
        }
    }

    /// Starts one daemon's repeating health-check task, paced by `spec.healthCheckInterval`.
    ///
    /// Each iteration sleeps for the interval against the injected clock, calls `healthCheck()`,
    /// and — mirroring `swissarmyhammer-lsp`'s `should_attempt_restart` — attempts
    /// `restartWithBackoff()` only when the daemon is unhealthy *and* landed in `.failed`
    /// afterward, leaving `.notFound`, `.notStarted`, and `.shuttingDown` daemons untouched.
    ///
    /// When the daemon has used its restart budget, the loop does not call
    /// `restartWithBackoff()`. It writes the "gives up" warning one time, not at each interval.
    /// A `forceRestart()` gives the daemon a new budget, thus a later give-up writes the warning
    /// again.
    /// - Parameters:
    ///   - command: The daemon's server command, used only for log messages.
    ///   - spec: The spec supplying the health-check pacing interval.
    ///   - daemon: The daemon this task health-checks and restarts.
    /// - Returns: The repeating task, cancelled by `shutdown()`.
    private func startHealthLoop(
        command: String,
        spec: ServerSpec,
        daemon: LSPDaemon<Connection>
    ) -> Task<Void, Never> {
        let daemonClock = clock
        return Task {
            var hasWarnedGivingUp = false
            while !Task.isCancelled {
                do {
                    try await daemonClock.sleep(for: spec.healthCheckInterval)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                guard await !daemon.healthCheck() else { continue }
                guard await Self.isFailed(daemon) else { continue }
                // Re-checked immediately before the restart call: `shutdown()` cancels this task
                // and then awaits its completion before tearing the daemon down, so bailing out
                // here (rather than starting a restart that `shutdown()` would otherwise have to
                // race) guarantees a shutdown that lands between the state check above and this
                // point can never be undone by a subsequent restart.
                guard !Task.isCancelled else { return }
                await Self.restart(daemon, command: command, hasWarnedGivingUp: &hasWarnedGivingUp)
            }
        }
    }

    /// Whether `daemon` is in `.failed`. This function only reads the state of the daemon.
    /// - Parameter daemon: The daemon to examine.
    /// - Returns: `true` when the state of the daemon is `.failed`.
    private static func isFailed(_ daemon: LSPDaemon<Connection>) async -> Bool {
        guard case .failed = await daemon.state() else { return false }
        return true
    }

    /// Restarts `daemon` with backoff, or, when its restart budget is used, writes the "gives up"
    /// warning if the loop did not write it yet.
    /// - Parameters:
    ///   - daemon: The daemon in `.failed`.
    ///   - command: The daemon's server command, used only for log messages.
    ///   - hasWarnedGivingUp: Whether the loop wrote the "gives up" warning for the current
    ///     budget. This call sets it to `true` when it writes the warning, and to `false` when the
    ///     daemon has a budget again.
    private static func restart(
        _ daemon: LSPDaemon<Connection>,
        command: String,
        hasWarnedGivingUp: inout Bool
    ) async {
        guard await !daemon.hasExhaustedRestarts() else {
            if !hasWarnedGivingUp {
                Log.lsp.warning(
                    "the language server daemon gives up the restarts after too many consecutive failures",
                    metadata: Log.serverMetadata(server: command)
                )
                hasWarnedGivingUp = true
            }
            return
        }
        hasWarnedGivingUp = false
        do {
            try await daemon.restartWithBackoff()
        } catch {
            Log.lsp.warning(
                "an attempt to start the language server daemon again failed",
                metadata: Log.serverFailureMetadata(server: command, error: error)
            )
        }
    }

    /// Gracefully shuts down every managed daemon concurrently.
    ///
    /// Cancels every daemon's health-check *and* install task, then *awaits* each one's actual
    /// completion before calling any daemon's own `shutdown()`. Cancelling alone isn't enough: a
    /// health-loop task already past its pre-restart cancellation check (see `startHealthLoop`),
    /// or an install task already past its own pre-restart cancellation check (see
    /// `startInstallTask`), is mid-flight inside `daemon.restartWithBackoff()`/`forceRestart()` —
    /// an actor call that doesn't itself observe cancellation — so it could otherwise still be
    /// running — and could still resurrect the daemon to `.running` — concurrently with, or even
    /// after, this method calls `daemon.shutdown()`. Waiting for every health-loop and install
    /// task to finish first guarantees no in-flight restart is still racing `daemon.shutdown()` by
    /// the time it's called, so shutdown is always the last word, and it stays prompt: an
    /// in-flight install itself is cancelled and (per `ProcessInstallRunner`'s own cancellation
    /// handling) torn down quickly rather than run to completion. Managed daemon entries are
    /// preserved — `status()` still reports them, now `.notStarted` — matching
    /// `swissarmyhammer-lsp`'s `shutdown` (a fleet shutdown never removes daemon entries).
    ///
    /// Each preserved entry is stopped: it has no health-check task. A later `start()` starts the
    /// stopped servers again (see `start()`).
    ///
    /// A `start()` spawn round can run when this method is called. The method first sets the
    /// stop state to `.stopping`, thus the round does not register a daemon that it makes after
    /// this point (see `stopState`). Then it cancels the round and waits until the round is
    /// complete, before it reads `managedDaemons`. Thus a daemon that the round registered before
    /// the stop state changed is shut down here, and no daemon or health loop of the round runs
    /// after this method returns. A second `shutdown()` during this one waits for this one.
    func shutdown() async {
        if case .stopping(let shutdownRound) = stopState {
            await shutdownRound.value
            return
        }
        let shutdownRound = Task { await self.performShutdown() }
        stopState = .stopping(shutdownRound)
        await shutdownRound.value
    }

    /// Does the work of one `shutdown()`; see `shutdown()` for the wrapper that lets a second
    /// call wait for this one. Sets the stop state to `.stopped` when it is complete.
    private func performShutdown() async {
        await cancelInFlightStart()

        let healthLoopTasks = managedDaemons.values.compactMap(\.healthLoopTask)
        let installTasks = managedDaemons.values.compactMap(\.installTask)
        for command in managedDaemons.keys {
            managedDaemons[command]?.healthLoopTask?.cancel()
            managedDaemons[command]?.healthLoopTask = nil
            managedDaemons[command]?.installTask?.cancel()
            managedDaemons[command]?.installTask = nil
        }
        for healthLoopTask in healthLoopTasks {
            await healthLoopTask.value
        }
        for installTask in installTasks {
            await installTask.value
        }

        let daemons = managedDaemons.values.map(\.daemon)
        await withTaskGroup(of: Void.self) { group in
            for daemon in daemons {
                group.addTask { await daemon.shutdown() }
            }
        }
        stopState = .stopped
    }

    /// Cancels the `start()` spawn round that runs, if one runs, and waits until it is complete.
    ///
    /// A cancel does not stop a connection factory or a handshake call that does not look for
    /// cancellation, thus the wait can last until that call returns. The round then sees the
    /// stop state and shuts down each daemon that it did not register yet.
    private func cancelInFlightStart() async {
        guard let inFlightStart else {
            return
        }
        inFlightStart.cancel()
        _ = try? await inFlightStart.value
    }

    // MARK: - Status and control

    /// A snapshot of every managed daemon's current state, sorted by command for deterministic
    /// output.
    /// - Returns: One `ServerStatus` per managed daemon.
    func status() async -> [ServerStatus] {
        var statuses: [ServerStatus] = []
        for (command, managed) in managedDaemons {
            let state = await managed.daemon.state()
            statuses.append(ServerStatus(command: command, state: state))
        }
        return statuses.sorted { $0.command < $1.command }
    }

    /// Force-restarts the managed daemon for `command`, bypassing backoff.
    /// - Parameter command: The server command identifying which managed daemon to restart.
    /// - Throws: `CodeContextError.notFound` if no daemon is managed for `command`; otherwise
    ///   whatever the daemon's `forceRestart()` throws.
    func forceRestart(command: String) async throws {
        guard let managed = managedDaemons[command] else {
            throw CodeContextError.notFound("no LSP daemon managing command: \(command)")
        }
        try await managed.daemon.forceRestart()
    }

    // MARK: - Session routing

    /// The current session for the daemon serving `fileExtension`, if that language has a
    /// registered server and its daemon is running.
    ///
    /// Routes through `Languages.module(forFileExtension:)` to find the owning module, then that
    /// module's `languageServer.command` to find the managed daemon — so extensions sharing one
    /// server (e.g. `"ts"` and `"tsx"` both routing to `typescript-language-server`) return the
    /// same session.
    /// - Parameter fileExtension: The extension to route, without a leading dot, matched
    ///   case-insensitively (see `Languages.module(forFileExtension:)`).
    /// - Returns: The routed daemon's current session, or `nil` if the extension is unregistered,
    ///   its module has no language server, or that server's daemon isn't currently running.
    func session(forFileExtension fileExtension: String) async -> LspSession<Connection>? {
        guard let module = Languages.module(forFileExtension: fileExtension),
            let spec = module.languageServer,
            let managed = managedDaemons[spec.command]
        else {
            return nil
        }
        return await managed.daemon.session()
    }

    /// Every running session among the managed daemons, in command-sorted order.
    ///
    /// Useful for a document-less request that each language can answer, for example
    /// `workspace/symbol`: the caller reads `LspSession.capabilities` to keep only the sessions
    /// that have the method, and `LspSession.serverName` to name the others.
    /// - Returns: One session for each managed daemon that is running; empty when none is running.
    func sessions() async -> [LspSession<Connection>] {
        var running: [LspSession<Connection>] = []
        for command in managedDaemons.keys.sorted() {
            guard let managed = managedDaemons[command] else { continue }
            if let session = await managed.daemon.session() {
                running.append(session)
            }
        }
        return running
    }

    /// The first running session among every managed daemon, in command-sorted order.
    ///
    /// Useful for a caller that needs *some* live LSP session regardless of language, e.g. a health
    /// probe.
    /// - Returns: The first non-`nil` session found, or `nil` if no managed daemon is running.
    func anySession() async -> LspSession<Connection>? {
        await sessions().first
    }

    // MARK: - Test support

    /// Installs (or clears) `daemonConstructedHookForTesting`.
    ///
    /// Test-only seam; see `daemonConstructedHookForTesting`'s documentation.
    /// - Parameter hook: Called once per `LSPDaemon` this supervisor constructs, with the spec it
    ///   was built from. Pass `nil` to remove a previously installed hook.
    func setDaemonConstructedHookForTesting(_ hook: (@Sendable (ServerSpec) -> Void)?) {
        daemonConstructedHookForTesting = hook
    }

    /// Installs (or clears) `installTriggerHookForTesting`.
    ///
    /// Test-only seam; see `installTriggerHookForTesting`'s documentation.
    /// - Parameter hook: Awaited once per install trigger, before the install task starts. Pass
    ///   `nil` to remove a previously installed hook.
    func setInstallTriggerHookForTesting(_ hook: (@Sendable () async -> Void)?) {
        installTriggerHookForTesting = hook
    }

    /// Directly inserts an already-configured daemon into this supervisor's managed fleet and
    /// starts its health-check loop, bypassing `start()`'s project-detection step.
    ///
    /// Test-only seam: mirrors `swissarmyhammer-lsp`'s test-only `insert_daemon` helper. Lets
    /// supervisor tests drive a daemon that was built and started independently (e.g. under a
    /// `ServerSpec` whose `command` is a real, PATH-resolvable executable so its handshake can
    /// actually complete against a scripted connection) without depending on real project detection
    /// or an installed language-server binary. `spec` need not be the same spec the daemon was
    /// constructed with — only `spec.command` (the routing/dedupe key) and
    /// `spec.healthCheckInterval` (the health loop's pacing) matter here.
    /// - Parameters:
    ///   - spec: The spec identifying the daemon by `spec.command` and supplying its health-check
    ///     interval.
    ///   - daemon: The daemon to manage.
    func insertDaemonForTesting(spec: ServerSpec, daemon: LSPDaemon<Connection>) {
        // Cancel any prior entry's health-loop and install tasks under this command first,
        // mirroring `start()`'s own dedupe-by-command guard: overwriting a managed entry must
        // never leak either task it displaces.
        managedDaemons[spec.command]?.healthLoopTask?.cancel()
        managedDaemons[spec.command]?.installTask?.cancel()
        registerManagedDaemon(spec: spec, daemon: daemon)
    }

    /// Runs `performStart()`'s real spawn-then-register-then-maybe-auto-install pipeline against
    /// `specs` supplied directly by a test, bypassing real project detection entirely.
    ///
    /// Test-only seam: `insertDaemonForTesting(spec:daemon:)` registers an already-built,
    /// already-started daemon and therefore never exercises `triggerAutoInstallIfNeeded(spec:daemon:)`
    /// — the auto-install tests need a spec's `LSPDaemon` to be freshly constructed and started by
    /// this supervisor itself (so its `.notFound` transition and the ensuing auto-install trigger
    /// happen for real), without depending on `ProjectDetection` finding a real project marker or a
    /// real language-server binary.
    ///
    /// As `start()`, the method first waits for a `shutdown()` that runs and clears the stop
    /// state. Unlike `start()`, the round does not go into `inFlightStart`, thus a `shutdown()`
    /// does not cancel it or wait for it, and only the stop state stops its registration.
    /// - Parameter specs: The specs to spawn and register, exactly as `performStart()` would with
    ///   specs from real project detection.
    func startForTesting(specs: [ServerSpec]) async {
        await clearStopState()
        await spawnAndRegister(specs: specs)
    }
}

extension LspSupervisor where Connection == ProcessLanguageServerConnection {
    /// Creates a supervisor wired to spawn real subprocess-backed daemons for `workspaceRoot`.
    /// - Parameters:
    ///   - workspaceRoot: The workspace root passed to project detection and every daemon's `rootUri`.
    ///   - clock: The clock every managed daemon and this supervisor's health loops sleep against.
    ///     Defaults to `ContinuousClock()`.
    ///   - autoInstall: The policy gating whether a `.notFound` daemon's binary is ever
    ///     auto-installed. It has no default: the host states it from the person's setting.
    /// - Returns: A supervisor whose `connectionFactory` spawns real child processes via
    ///   `LSPDaemon.processConnectionFactory(clock:)`.
    static func production(
        workspaceRoot: URL,
        clock: any Clock<Duration> = ContinuousClock(),
        autoInstall: LspAutoInstall
    ) -> LspSupervisor {
        LspSupervisor(
            workspaceRoot: workspaceRoot,
            clock: clock,
            autoInstall: autoInstall,
            connectionFactory: LSPDaemon<ProcessLanguageServerConnection>.processConnectionFactory(clock: clock)
        )
    }
}
