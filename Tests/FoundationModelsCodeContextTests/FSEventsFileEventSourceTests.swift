import FolderWatch
import FolderWatchTestSupport
import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests of `FSEventsFileEventSource`, the adapter of a `FolderWatcher`. Each test gives the
/// FSEvents events itself through `GivenFolderEvents`, and the marker pauses wait on a
/// `GivenClock`, so no test starts a real FSEvents stream or waits for a real time.
struct FSEventsFileEventSourceTests {
    /// Collects the events that a source gives to its handler.
    private actor ReceivedEvents {
        /// The events, in the order that they came.
        private(set) var events: [RawFileEvent] = []

        /// Adds one event.
        /// - Parameter event: The event.
        func append(_ event: RawFileEvent) {
            events.append(event)
        }
    }

    /// Starts a source on `root` with a watcher of `service`, gives `giveEvents` the service, and
    /// gives the first event that the handler gets. It returns only after the watch ended, thus
    /// no watch runs when the workspace is removed.
    /// - Parameters:
    ///   - root: The watched root.
    ///   - service: The fake FSEvents service of the watcher.
    ///   - giveEvents: Gives the events of the test to `service`.
    /// - Returns: The events that the handler got before the first one came, or an empty array
    ///   when none came in the time limit of the test.
    private static func firstEvents(
        of root: URL,
        service: GivenFolderEvents,
        afterGiving giveEvents: () async throws -> Void
    ) async throws -> [RawFileEvent] {
        let received = ReceivedEvents()
        let source = FSEventsFileEventSource(watcher: FolderWatcher(events: service, clock: GivenClock()))
        let subscription = source.start(rootDirectory: root) { event in
            await received.append(event)
        }
        return try await withAsyncCleanup {
            _ = await service.nextMarker()
            try await giveEvents()
            try await waitUntil { await !received.events.isEmpty }
            return await received.events
        } cleanup: {
            await subscription.stop()
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aChangeOfAFileGivesAChangedEventOfItsPath() async throws {
        try await withTemporaryWorkspace { root in
            let service = GivenFolderEvents()
            try write("fn a() {}", to: "a.rs", in: root)
            let fileURL = root.appendingPathComponent("a.rs")

            let events = try await Self.firstEvents(of: root, service: service) {
                service.give(changeAt: fileURL)
            }

            #expect(events == [RawFileEvent(url: URL(filePath: GivenFolderEvents.eventPath(of: fileURL)), kind: .changed)])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theProofOfTheRootGivesAnEventsLostEventOfTheRoot() async throws {
        try await withTemporaryWorkspace { root in
            let service = GivenFolderEvents()

            let events = try await Self.firstEvents(of: root, service: service) {
                service.give(markerOf: root)
            }

            #expect(events == [RawFileEvent(url: root, kind: .eventsLost)])
        }
    }
}
