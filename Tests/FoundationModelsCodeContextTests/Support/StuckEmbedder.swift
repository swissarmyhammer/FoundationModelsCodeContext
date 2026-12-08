import FoundationModelsExtras
import Synchronization

/// A `PooledEmbedding` test double whose each `embed(texts:)` call suspends until the test opens
/// its gate, and does not stop at a cancel.
///
/// It models an embedder that ignores cancellation and does not answer, for example a model that
/// waits on a lock or on a device. A test reads `inFlightCallCount` to know when a call waits.
///
/// The test must call `release()` before it ends. Each call that still waits then returns, thus no
/// task of the test stays suspended after the test.
struct StuckEmbedder: PooledEmbedding {
    /// The length of the vectors that a released call returns.
    private static let vectorLength = 8

    /// The gate that holds each call. A cancel does not open it.
    private let gate = AsyncGate()

    /// The number of calls that wait at the gate now.
    private let inFlight = InFlightCount()

    /// The number of `embed(texts:)` calls that wait at the gate now.
    var inFlightCallCount: Int {
        inFlight.value
    }

    /// Releases each call that waits, and each later call. A released call returns the vectors of
    /// `FakeEmbedder`.
    func release() async {
        await gate.open()
    }

    func embed(texts: [String]) async throws -> [[Float]] {
        inFlight.add(1)
        await gate.waitUntilOpen()
        inFlight.add(-1)
        return try await FakeEmbedder(vectorLength: Self.vectorLength).embed(texts: texts)
    }
}

/// A count behind a lock, which a call changes and a test reads from any task.
private final class InFlightCount: Sendable {
    /// The count.
    private let count = Mutex(0)

    /// The count now.
    var value: Int {
        count.withLock { $0 }
    }

    /// Adds `change` to the count.
    /// - Parameter change: The change of the count.
    func add(_ change: Int) {
        count.withLock { $0 += change }
    }
}
