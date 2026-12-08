import FoundationModelsExtras

/// An embedder whose each `embed(texts:)` call ends at a cancel of its caller or at a deadline,
/// also when the embedder that it wraps does not answer and ignores the cancel.
///
/// `CodeContext.stop()` cancels the index pass and waits for it. An embedder that ignores the
/// cancel and does not answer, for example a model that waits for a lock, would hold the pass, and
/// thus `stop()`, for all time. This wrapper runs the call of the wrapped embedder in a task of its
/// own, and the caller waits only for the first of three ends:
/// - the call returns or throws: the caller gets its result;
/// - the task of the caller is cancelled: the caller gets `CancellationError`;
/// - `timeout` elapses on `clock`: the caller gets `CodeContextError.timeout`.
///
/// At a cancel or at the deadline, the wrapper cancels the call and does not wait for it: a call
/// that ignores the cancel stays orphaned until it ends on its own, and its result goes nowhere.
/// The index pass skips the files of a call that times out, thus a later pass embeds them again.
///
/// The wrapper changes no text and no vector, thus it forwards the identity, the token limit and
/// the token counts of the wrapped embedder.
internal struct BoundedEmbedder: PooledEmbedding {
    /// The end of one call of the wrapped embedder: its vectors, or the error of the call, of the
    /// cancel or of the deadline.
    private typealias Outcome = Result<[[Float]], any Error>

    /// The embedder that makes the vectors.
    private let embedder: PooledEmbedding

    /// The longest time that one `embed(texts:)` call waits for the wrapped embedder.
    private let timeout: Duration

    /// The clock of the deadline.
    private let clock: any Clock<Duration>

    /// Wraps `embedder`.
    /// - Parameters:
    ///   - embedder: The embedder that makes the vectors.
    ///   - timeout: The longest time that one `embed(texts:)` call waits for `embedder`.
    ///   - clock: The clock of the deadline.
    internal init(embedder: PooledEmbedding, timeout: Duration, clock: any Clock<Duration>) {
        self.embedder = embedder
        self.timeout = timeout
        self.clock = clock
    }

    internal var embeddingIdentity: EmbeddingIdentity? {
        embedder.embeddingIdentity
    }

    internal func tokenLimit() async throws -> Int? {
        try await embedder.tokenLimit()
    }

    internal func tokenCounts(of texts: [String]) async throws -> [Int] {
        try await embedder.tokenCounts(of: texts)
    }

    /// Embeds `texts` with the wrapped embedder, and returns at the first end of the call, of the
    /// task of the caller, or of the deadline.
    /// - Parameter texts: The texts.
    /// - Returns: One vector for each text, in the order of `texts`.
    /// - Throws: The error of the wrapped embedder, `CancellationError` when the task of the caller
    ///   is cancelled first, and `CodeContextError.timeout` when the deadline elapses first.
    internal func embed(texts: [String]) async throws -> [[Float]] {
        let outcome = CancellableWaiters<Outcome?>(nil) { $0 != nil }
        let call = Task { [embedder] in
            let result: Outcome
            do {
                result = .success(try await embedder.embed(texts: texts))
            } catch {
                result = .failure(error)
            }
            Self.settle(outcome, with: result)
        }
        let deadline = Task { [clock, timeout] in
            guard (try? await clock.sleep(for: timeout)) != nil else { return }
            Self.settle(outcome, with: .failure(CodeContextError.timeout(timeout)))
        }
        await outcome.wait()
        call.cancel()
        deadline.cancel()
        guard let result = outcome.read({ $0 }) else {
            throw CancellationError()
        }
        return try result.get()
    }

    /// Records `result` as the end of the call, when no end is recorded yet.
    /// - Parameters:
    ///   - outcome: The end of the call, and the wait of the caller.
    ///   - result: The end to record.
    private static func settle(_ outcome: CancellableWaiters<Outcome?>, with result: Outcome) {
        outcome.update { recorded in
            recorded = recorded ?? result
        }
    }
}
