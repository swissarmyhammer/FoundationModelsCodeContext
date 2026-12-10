/// The order of two events of a test that stops a watcher while a flush is held: the release of
/// the held flush step, and the return of the stop.
actor StopOrderLog {
    /// One event that the log records.
    enum Event: Equatable {
        /// The held flush step continued: the test opened its gate.
        case flushStepReleased

        /// The stop call returned.
        case stopReturned
    }

    /// The recorded events, in order.
    private(set) var events: [Event] = []

    /// Records `event` after the events before it.
    /// - Parameter event: The event to record.
    func record(_ event: Event) {
        events.append(event)
    }
}
