import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for `BoundedEmbedder`: an embed call ends at a cancel or at its deadline, also when the
/// embedder it wraps does not answer, and the wrapper forwards what it does not change.
struct BoundedEmbedderTests {
    /// The deadline of each embed call in these tests, on a `ManualClock`.
    private static let timeout: Duration = .seconds(1)

    /// The length of the vectors of `FakeEmbedder` in these tests.
    private static let vectorLength = 4

    /// The token limit that `TokenReportingEmbedder` reports.
    private static let tokenLimit = 512

    /// The texts of each embed call in these tests.
    private static let texts = ["func greet() {}"]

    /// Returns `true` when `error` is `CodeContextError.timeout`.
    /// - Parameter error: The error that an `#expect(throws:)` call gives, or `nil`.
    /// - Returns: `true` only for `CodeContextError.timeout`.
    private static func isTimeout(_ error: CodeContextError?) -> Bool {
        if case .timeout = error {
            return true
        }
        return false
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anEmbedCallGivesTheVectorsOfTheEmbedderThatItWraps() async throws {
        let base = FakeEmbedder(vectorLength: Self.vectorLength)
        let bounded = BoundedEmbedder(embedder: base, timeout: Self.timeout, clock: ManualClock())

        let vectors = try await bounded.embed(texts: Self.texts)

        #expect(vectors == (try await base.embed(texts: Self.texts)))
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anEmbedCallThatOutlivesItsDeadlineThrowsTimeout() async throws {
        let base = StuckEmbedder()
        let clock = ManualClock()
        let bounded = BoundedEmbedder(embedder: base, timeout: Self.timeout, clock: clock)
        let call = Task { try await bounded.embed(texts: Self.texts) }
        await clock.waitForWaiter()

        clock.advance(by: Self.timeout)

        let error = await #expect(throws: CodeContextError.self) {
            _ = try await call.value
        }
        await base.release()
        #expect(Self.isTimeout(error), "the call ends at its deadline with a timeout, got \(String(describing: error))")
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCancelledEmbedCallThrowsCancellationWhileTheEmbedderIgnoresTheCancel() async throws {
        let base = StuckEmbedder()
        let bounded = BoundedEmbedder(embedder: base, timeout: Self.timeout, clock: ManualClock())
        let call = Task { try await bounded.embed(texts: Self.texts) }
        try await waitUntil { base.inFlightCallCount >= 1 }

        call.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await call.value
        }
        await base.release()
    }

    @Test
    func theWrapperForwardsTheIdentityOfTheEmbedder() {
        let bounded = BoundedEmbedder(embedder: TokenReportingEmbedder(), timeout: Self.timeout, clock: ManualClock())

        #expect(bounded.embeddingIdentity == TokenReportingEmbedder.identity)
    }

    @Test
    func theWrapperForwardsTheTokenLimitOfTheEmbedder() async throws {
        let bounded = BoundedEmbedder(embedder: TokenReportingEmbedder(), timeout: Self.timeout, clock: ManualClock())

        #expect(try await bounded.tokenLimit() == Self.tokenLimit)
    }

    @Test
    func theWrapperForwardsTheTokenCountsOfTheEmbedder() async throws {
        let bounded = BoundedEmbedder(embedder: TokenReportingEmbedder(), timeout: Self.timeout, clock: ManualClock())

        #expect(try await bounded.tokenCounts(of: Self.texts) == Self.texts.map(\.count))
    }

    /// An embedder that reports an identity, a token limit and token counts, and makes no vector.
    private struct TokenReportingEmbedder: PooledEmbedding {
        /// The identity that the embedder reports.
        static let identity = EmbeddingIdentity("token-reporting")

        var embeddingIdentity: EmbeddingIdentity? {
            Self.identity
        }

        func embed(texts: [String]) async throws -> [[Float]] {
            []
        }

        func tokenLimit() async throws -> Int? {
            BoundedEmbedderTests.tokenLimit
        }

        func tokenCounts(of texts: [String]) async throws -> [Int] {
            texts.map(\.count)
        }
    }
}
