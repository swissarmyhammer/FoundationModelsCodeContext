@testable import FoundationModelsCodeContext

/// A weak reference to a context, which a test reads to see whether the context deinits.
///
/// A test that drops a context with no `stop()` keeps only this reference. When no task of the
/// context holds it, the context deinits and `context` becomes `nil`.
final class WeakContext: Sendable {
    /// The context, or `nil` after it deinits.
    weak let context: CodeContext<FakeLanguageServerConnection>?

    /// Makes a weak reference to `context`.
    /// - Parameter context: The context.
    init(_ context: CodeContext<FakeLanguageServerConnection>) {
        self.context = context
    }
}
