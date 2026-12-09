import FoundationModelsExtras

/// An embedder whose each `embed(texts:)` call ends at a cancel of its caller, also when the
/// embedder that it wraps does not answer and ignores the cancel.
///
/// `CodeContext.stop()` cancels the index pass and waits for it. An embedder that ignores the
/// cancel and does not answer, for example a model that waits for a lock, would hold the pass, and
/// thus `stop()`, for all time. This wrapper runs the call of the wrapped embedder in a task of its
/// own, and the caller waits only for the first of two ends:
/// - the call returns or throws: the caller gets its result;
/// - the task of the caller is cancelled: the caller gets `CancellationError`.
///
/// The wrapper sets no deadline of its own: a call that nobody cancels waits for the wrapped
/// embedder, also when the embedder is slow. At a cancel, the wrapper cancels the call and does not
/// wait for it: a call that ignores the cancel stays orphaned until it ends on its own, and its
/// result goes nowhere.
///
/// The wrapper changes no text and no vector, thus it forwards the identity, the token limit and
/// the token counts of the wrapped embedder.
internal struct BoundedEmbedder: PooledEmbedding {
    /// The end of one call of the wrapped embedder: its vectors, or the error of the call or of the
    /// cancel.
    private typealias Outcome = Result<[[Float]], any Error>

    /// The embedder that makes the vectors.
    private let embedder: PooledEmbedding

    /// Wraps `embedder`.
    /// - Parameter embedder: The embedder that makes the vectors.
    internal init(embedder: PooledEmbedding) {
        self.embedder = embedder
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

    /// Embeds `texts` with the wrapped embedder, and returns at the first end of the call or of the
    /// task of the caller.
    /// - Parameter texts: The texts.
    /// - Returns: One vector for each text, in the order of `texts`.
    /// - Throws: The error of the wrapped embedder, and `CancellationError` when the task of the
    ///   caller is cancelled first.
    internal func embed(texts: [String]) async throws -> [[Float]] {
        let outcome = CancellableWaiters<Outcome?>(nil) { $0 != nil }
        let call = Task { [embedder] in
            let result: Outcome
            do {
                result = .success(try await embedder.embed(texts: texts))
            } catch {
                result = .failure(error)
            }
            outcome.update { $0 = result }
        }
        await outcome.wait()
        call.cancel()
        guard let result = outcome.read({ $0 }) else {
            throw CancellationError()
        }
        return try result.get()
    }
}
