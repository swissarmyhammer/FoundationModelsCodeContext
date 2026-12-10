import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for a language-server notification that arrives after `LspSupervisor.shutdown()`.
///
/// The notification stream of a `FakeLanguageServerConnection` does not end when the daemon
/// releases the connection, thus `emit(notification:)` after the shutdown models a server that
/// still sends a message while the process exits. No real child process starts.
struct LspSupervisorLateNotificationTests {
    /// The document of the late notification.
    private static let uri = DocumentURI("file:///tmp/late.fake")

    /// A diagnostic that a test sends after the shutdown.
    private static let lateDiagnostic = Diagnostic(
        range: LSPRange(start: Position(line: 0, character: 0), end: Position(line: 0, character: 1)),
        severity: .error,
        code: nil,
        source: nil,
        message: "late"
    )

    /// A `publishDiagnostics` notification after `shutdown()` reaches no diagnostics subscriber
    /// of the session of the stopped server: the subscription stream of the session ends at the
    /// shutdown, thus no diagnostics operation gets work from the late notification.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDiagnosticsNotificationAfterTheShutdownReachesNoSubscriber() async throws {
        let connectionBox = Box<FakeLanguageServerConnection?>(nil)
        let supervisor = LspSupervisor<FakeLanguageServerConnection>(
            workspaceRoot: LspSupervisorTests.workspaceRoot,
            clock: ManualClock(),
            autoInstall: LspAutoInstall(isEnabled: false),
            connectionFactory: fakeConnectionFactory(
                pid: 1,
                processState: ProcessState(),
                configureConnection: { connection in await connectionBox.set(connection) }
            )
        )
        await supervisor.startForTesting(specs: [LspSupervisorTests.serverSpec()])
        let session = try #require(await supervisor.anySession())
        let connection = try #require(await connectionBox.value)
        var updates = await session.diagnosticUpdates().makeAsyncIterator()

        await supervisor.shutdown()
        await connection.emit(notification: .publishDiagnostics(uri: Self.uri, diagnostics: [Self.lateDiagnostic]))

        #expect(await updates.next() == nil)
    }
}
