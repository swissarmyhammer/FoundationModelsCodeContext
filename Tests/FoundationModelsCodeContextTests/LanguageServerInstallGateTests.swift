import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests that the person's `autoInstall` setting, and only that setting, decides the install of
/// a missing language server, for each caller of a start.
///
/// The host states the setting with `LspAutoInstall(isEnabled:)`; it has no default. Each caller
/// (the host's session start, a call of the endpoint) installs under the same setting.
///
/// Each test counts the runs of a spy install runner (``FakeInstallRunner``), so no real
/// installer runs. The missing server is the server of each detected project, and its binary is
/// on no search path. The installer tool `true` is on the PATH of each machine, so
/// `ServerInstaller` reaches the runner when the setting allows an install.
struct LanguageServerInstallGateTests {
    // MARK: - Constants

    /// The project marker that makes the workspace a Rust project, thus a project whose server
    /// is the missing server.
    private static let projectMarker = "Cargo.toml"

    /// The text of ``projectMarker``.
    private static let projectMarkerSource = "[package]\nname = \"fixture\""

    /// The one source file of the fixture.
    private static let fixtureFile = "lib.rs"

    /// The text of ``fixtureFile``.
    private static let fixtureSource = "fn greet() -> i32 {\n    1\n}\n"

    /// The mutation that starts the language servers.
    private static let startDocument = "mutation { startLsp { command state } }"

    /// How long a test that proves no install waits for an install that must not come. Not a
    /// time limit: a slow scheduler only gives a defective start less time to be caught.
    private static let noInstallSettleTime: Duration = .milliseconds(100)

    // MARK: - Callers

    /// One caller that starts the language servers of a workspace with a missing server.
    enum Caller: String, CaseIterable, CustomTestStringConvertible {
        /// The host's session start, `CodeContext.start()`.
        case sessionStart

        /// A call of the `codeContext` endpoint.
        case endpointCall

        /// The name of the caller in the test report.
        var testDescription: String {
            rawValue
        }

        /// Starts the language servers of `context` as this caller. The session start runs on a
        /// workspace that already has the project marker; each other caller first runs the
        /// session start with no marker, then writes the marker, then starts the servers again.
        ///
        /// - Parameter context: The context, not started.
        /// - Throws: The error of the start.
        func start(_ context: CodeContext<FakeLanguageServerConnection>) async throws {
            switch self {
            case .sessionStart:
                try await context.start()
            case .endpointCall:
                _ = try await CodeContextGraphTests.run(
                    startDocument, on: try await Self.graphAfterTheProjectAppears(context))
            }
        }

        /// Whether the workspace has the project marker before the session start.
        var hasTheMarkerAtTheSessionStart: Bool {
            self == .sessionStart
        }

        /// Runs the session start of `context` on a workspace with no project marker, thus a
        /// start that manages no server and installs nothing, then writes the marker, so that the
        /// next start detects the project of the missing server.
        ///
        /// - Parameter context: The context, not started.
        /// - Returns: The endpoint over the started context.
        /// - Throws: The error of the start or of the write.
        private static func graphAfterTheProjectAppears(
            _ context: CodeContext<FakeLanguageServerConnection>
        ) async throws -> CodeContextGraph {
            try await context.start()
            await context.waitForFirstIndexPass()
            try write(projectMarkerSource, to: projectMarker, in: context.rootDirectory)
            return try CodeContextGraph(context: context)
        }
    }

    // MARK: - Tests

    /// When the person's setting is off, a start of any caller calls the installer zero times.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: Caller.allCases)
    func aStartCallsTheInstallerZeroTimesWhenTheSettingIsOff(caller: Caller) async throws {
        try await Self.withMissingServerContext(autoInstall: false, caller: caller) { context, runner in
            try await caller.start(context)
            try await Task.sleep(for: Self.noInstallSettleTime)

            #expect(await runner.invocations.isEmpty)
        }
    }

    /// When the person's setting is on, a start of any caller calls the installer.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: Caller.allCases)
    func aStartCallsTheInstallerWhenTheSettingIsOn(caller: Caller) async throws {
        try await Self.withMissingServerContext(autoInstall: true, caller: caller) { context, runner in
            try await caller.start(context)

            try await waitUntil { await runner.invocations.count == 1 }
        }
    }

    // MARK: - Setup

    /// Makes a context, not started, over a workspace with one Rust file, whose every detected
    /// project gets the missing server, and gives it to `body`. The context stops after `body`.
    ///
    /// - Parameters:
    ///   - autoInstall: The person's `autoInstall` setting.
    ///   - caller: The caller of the test, which decides whether the workspace has the project
    ///     marker before the session start.
    ///   - body: The test body: the context and the spy runner.
    /// - Throws: The error of the setup or of `body`.
    private static func withMissingServerContext(
        autoInstall: Bool,
        caller: Caller,
        _ body: (CodeContext<FakeLanguageServerConnection>, FakeInstallRunner) async throws -> Void
    ) async throws {
        try await withTemporaryWorkspace { root in
            try write(fixtureSource, to: fixtureFile, in: root)
            if caller.hasTheMarkerAtTheSessionStart {
                try write(projectMarkerSource, to: projectMarker, in: root)
            }
            let runner = FakeInstallRunner()
            let context = try await CodeContext<FakeLanguageServerConnection>(
                rootDirectory: root,
                embedder: nil,
                selection: selectingEveryCandidateFactory(),
                eventSource: FakeFileEventSource(),
                autoInstall: autoInstall ? .withoutFailureRecord : LspAutoInstall(isEnabled: false),
                installRunner: runner,
                serverSpecs: missingServerSpecs(command: "fake-missing-language-server-\(UUID().uuidString)"),
                connectionFactory: fakeConnectionFactory(pid: FakeRustServer.pid, processState: ProcessState())
            )
            try await withAsyncCleanup {
                try await body(context, runner)
            } cleanup: {
                await context.stop()
            }
        }
    }

    /// Gives one spec of the missing server for each detected project: its binary is on no
    /// search path, and its installer tool is on the PATH.
    ///
    /// - Parameter command: The command of the missing server.
    /// - Returns: The spec mapping that the context gives to its supervisor.
    private static func missingServerSpecs(command: String) -> ServerSpecsForProjects {
        { projects in
            projects.isEmpty
                ? []
                : [.missingServer(command: command, languageIDs: ["rust"])]
        }
    }
}
