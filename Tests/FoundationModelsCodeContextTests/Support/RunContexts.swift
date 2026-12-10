import Foundation
import FoundationModels
import FoundationModelsExtras
import Synchronization
import Testing

/// The `ToolContext` of each kind of model run, for a test of a call whose
/// origin the gate of an endpoint reads (`GraphQLGate.check`).
enum RunContexts {
    /// The tool of the context of a model run.
    private static let modelRunTool = "graphql"

    /// The op of the context of a model run.
    private static let modelRunOp = "run graphql"

    /// The settle period of an inline call of the context of a model run, in
    /// seconds: the value that Extras gave as its default before a host had
    /// to state it (`ToolMount.defaultInlineSettleGrace`, 6 s).
    private static let modelRunInlineSettleGrace: TimeInterval = 6

    /// The cap of the corrective retries of the context of a model run: the
    /// value that `OperationTool` gave as its default before a host had to
    /// state it (`retryCap`, 2).
    private static let modelRunCorrectiveRetryCap = 2

    /// Makes the run plane of a session of a test: headless. No user is
    /// present in a test to answer a question, so a question of the run ends
    /// at once with a cancel instead of waiting for an answer that never
    /// comes.
    ///
    /// - Returns: The run plane.
    private static func headlessRunPlane() -> RunPlane {
        RunPlane(userPresence: .headless)
    }

    /// Makes the context of a root model run: a session with no parent, on a
    /// headless run plane (``headlessRunPlane()``). No person sees a notice
    /// of a test, so the context drops each one (`DroppingPersonNoticeSink`).
    /// Its working directory is `nil`: no test that uses it reads the folder
    /// of the session, because the graph reads its folder from
    /// `CodeContext.rootDirectory`.
    ///
    /// - Returns: The context.
    static func modelRun() -> ToolContext {
        ToolContext(
            sessionID: .init(), runPlane: headlessRunPlane(), sink: DiscardingEventSink(), tool: modelRunTool,
            op: modelRunOp, completionToken: RunPlane.makeCompletionToken(), isCancelled: { false },
            inlineSettleGrace: modelRunInlineSettleGrace, correctiveRetryCap: modelRunCorrectiveRetryCap,
            personNoticeSink: DroppingPersonNoticeSink(), workingDirectory: nil)
    }

    /// Makes the context of a child agent run: the context of a real call
    /// that the site of a child session of a model run mounts, thus its
    /// `parentSessionID` is the session of the model run. The child session
    /// is headless too: a child agent run has no user of its own to answer a
    /// question. Its working directory is `nil`, as for ``modelRun()``: no
    /// test that uses it reads the folder of the session.
    ///
    /// - Returns: The context.
    /// - Throws: When the mounted call reads no context.
    static func childRun() async throws -> ToolContext {
        let site = modelRun().childSite(
            sessionID: .init(), runPlane: headlessRunPlane(), sink: DiscardingEventSink(), workingDirectory: nil)
        let capture = ContextCaptureTool()
        let mounted = try #require(
            ToolMounting.makeWrapped(tool: capture, site: site, configuration: .synchronous)
                as? any Tool<ContextCaptureTool.Arguments, String>)
        _ = try await mounted.call(arguments: ContextCaptureTool.Arguments(note: ""))
        return try #require(capture.context, "the call in the child session read no context")
    }
}

/// A sink that drops each event, for a context whose events no test reads.
private struct DiscardingEventSink: OperationEventSink {
    /// Drops `event`.
    ///
    /// - Parameter event: The event to drop.
    func post(event: OperationEvent) async {}
}

/// A tool that keeps the `ToolContext` of its call, so that a test can run
/// code in the context of a call that a mount site makes.
private final class ContextCaptureTool: Tool, Sendable {
    /// The arguments of the tool: one note that the tool ignores.
    @Generable
    struct Arguments {
        /// A note that the tool ignores.
        let note: String
    }

    /// The name of the tool.
    let name = "context_capture"

    /// The description of the tool.
    let description = "Keeps the context of its call."

    /// The context of the last call, or `nil` before a call.
    private let captured = Mutex<ToolContext?>(nil)

    /// The context of the last call, or `nil` before a call.
    var context: ToolContext? {
        captured.withLock { $0 }
    }

    /// Keeps the context of the call.
    ///
    /// - Parameter arguments: The arguments, which the tool ignores.
    /// - Returns: A short text.
    func call(arguments: Arguments) async throws -> String {
        let current = ToolContext.current
        captured.withLock { $0 = current }
        return "kept"
    }
}
