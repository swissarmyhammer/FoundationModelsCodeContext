import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for `CodeContextManager`: the open-or-get lifecycle, the overlap rule (descendant
/// routing / ancestor rejection), lazy git-root routing via `context(containing:)`, failed-start
/// non-registration, and `close`/`shutdown` bookkeeping.
///
/// Driven entirely against `FakeLanguageServerConnection` and `FakeEmbedder` via the internal
/// general initializer (never the `public` `where Connection == ProcessLanguageServerConnection`
/// convenience initializer) — mirroring `CodeContextE2ETests`'s own setup. Fixtures deliberately
/// omit project-marker files so no real LSP daemon ever spawns.
struct CodeContextManagerTests {
    // MARK: - Fixtures

    /// Builds a `CodeContextManager<FakeLanguageServerConnection>` wired to a fake filesystem-event
    /// source and a fake LSP connection factory (never actually invoked in these tests, since no
    /// fixture here has a detected project/server spec).
    /// - Parameters:
    ///   - embedder: The embedder that the manager gives to each context. `nil` turns the
    ///     embedding layer off. The default is a `FakeEmbedder`.
    ///   - indexDirectory: Gives the index directory of each root, or `nil` for the default
    ///     `<root>/.code-context`.
    /// - Returns: A manager wired to fake filesystem-event and connection sources for testing.
    private static func makeManager(
        embedder: PooledEmbedding? = FakeEmbedder(vectorLength: embeddingDimension),
        indexDirectory: (@Sendable (URL) -> URL)? = nil
    ) async -> CodeContextManager<FakeLanguageServerConnection> {
        await CodeContextManager<FakeLanguageServerConnection>(
            embedder: embedder,
            selection: unusedSelection,
            eventSource: FakeFileEventSource(),
            autoInstall: LspAutoInstall(isEnabled: false),
            indexDirectory: indexDirectory,
            connectionFactory: fakeConnectionFactory(pid: 1, processState: ProcessState())
        )
    }

    /// The vector dimension of the default `FakeEmbedder` that `makeManager(embedder:)` uses.
    private static let embeddingDimension = 8

    /// Returns `true` when `error` is `CodeContextError.embeddingDisabled`.
    /// - Parameter error: The error that an `#expect(throws:)` call gives, or `nil`.
    /// - Returns: `true` only for `CodeContextError.embeddingDisabled`.
    private static func isEmbeddingDisabled(_ error: CodeContextError?) -> Bool {
        if case .embeddingDisabled = error {
            return true
        }
        return false
    }

    /// Writes a minimal, deterministic Swift fixture file into `root`, with no project marker.
    /// - Parameters:
    ///   - root: The directory to write the fixture file into.
    ///   - fileName: The fixture file's name, relative to `root`. Defaults to `"Fixture.swift"`.
    private static func writeFixture(in root: URL, fileName: String = "Fixture.swift") throws {
        try write("func fixtureSymbol() -> Int { 1 }\n", to: fileName, in: root)
    }

    /// Creates `url` as a directory containing a `.git` directory, mirroring a normal
    /// (non-worktree) git repository root — mirrors `RootDiscoveryTests`'s own helper.
    /// - Parameter url: The URL at which to create a git repository.
    /// - Throws: File system errors from directory creation.
    private static func makeGitDirRepo(at url: URL) throws {
        try FileManager.default.createDirectory(at: url.appendingPathComponent(".git"), withIntermediateDirectories: true)
    }

    /// Calls `manager.context(for: root)` and captures its outcome as a `Result` rather than
    /// throwing, so a caller can run two of these concurrently via `async let` and inspect both
    /// outcomes afterward without either one's thrown error unwinding past the other.
    /// - Parameters:
    ///   - manager: The manager to call `context(for:)` on.
    ///   - root: The workspace root to open or fetch.
    /// - Returns: A Result capturing either the outcome of the context open or the error that
    ///   occurred.
    private static func attemptOpen(
        manager: CodeContextManager<FakeLanguageServerConnection>, root: URL
    ) async -> Result<CodeContext<FakeLanguageServerConnection>, Error> {
        do {
            return .success(try await manager.context(for: root))
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Same-root identity

    @Test
    func contextForSameRootTwiceReturnsIdenticalInstanceAndStartsOnce() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()

            let first = try await manager.context(for: root)
            await first.waitForFirstIndexPass()
            let second = try await manager.context(for: root)

            #expect(first === second)
            let status = await first.indexStatus()
            #expect(status.filesWalked > 0)

            await manager.shutdown()
        }
    }

    // MARK: - Concurrent dedupe

    @Test
    func concurrentContextForSameRootCreatesExactlyOneContext() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()

            async let first = manager.context(for: root)
            async let second = manager.context(for: root)
            let (contextA, contextB) = try await (first, second)

            #expect(contextA === contextB)
            #expect(await manager.state.roots == [root.standardizedFileURL])

            await manager.shutdown()
        }
    }

    /// Concurrently opens two brand-new roots — one nested inside the other, neither previously
    /// registered — and proves the manager never ends up with two live, started contexts for
    /// overlapping roots, regardless of which of the two calls happens to reach the actor's
    /// synchronous overlap check first.
    ///
    /// Without also consulting `inFlightOpens` (not just `contexts`) in the overlap rule, both
    /// calls could pass the check simultaneously (neither root is registered yet) and each build
    /// its own `CodeContext` — the exact cross-root race the overlap rule exists to prevent.
    /// Whichever call wins the race, this asserts one of two valid outcomes: both calls resolve
    /// to the *same* context (the child deduped onto its still-opening parent), or the ancestor
    /// open is rejected with `.overlappingRoot` naming the child that claimed the subtree first.
    /// Both calls failing, or both succeeding with two *different* contexts, are bugs.
    /// - Throws: File system errors from creating the temporary workspace or writing the
    ///   parent/child fixture files. Both concurrent opens' own errors are captured via
    ///   `attemptOpen`'s `Result` rather than rethrown here.
    @Test
    func concurrentOpensOfNestedBrandNewRootsNeverProduceTwoLiveOverlappingContexts() async throws {
        try await withTemporaryWorkspace { root in
            let parent = root
            let child = root.appendingPathComponent("child")
            try Self.writeFixture(in: parent, fileName: "Parent.swift")
            try Self.writeFixture(in: child, fileName: "Child.swift")
            let manager = await Self.makeManager()

            async let parentOutcome = Self.attemptOpen(manager: manager, root: parent)
            async let childOutcome = Self.attemptOpen(manager: manager, root: child)
            let (firstOutcome, secondOutcome) = await (parentOutcome, childOutcome)

            switch (firstOutcome, secondOutcome) {
            case (.success(let parentContext), .success(let childContext)):
                // The only valid double-success is both calls resolving to the identical
                // (parent) context — never two distinct, independently-started contexts.
                #expect(parentContext === childContext)
            case (.success, .failure(let error)), (.failure(let error), .success):
                // Match the sequential overlap test's specificity: the rejected concurrent open
                // must fail with `.overlappingRoot` specifically, not merely `any CodeContextError`.
                if case .overlappingRoot = error as? CodeContextError {
                    // Expected: the ancestor lost the race and was rejected because the child
                    // already claimed the subtree.
                } else {
                    Issue.record("expected CodeContextError.overlappingRoot, got \(error)")
                }
            case (.failure, .failure):
                Issue.record("both concurrent opens failed: \(firstOutcome) / \(secondOutcome)")
            }

            await manager.shutdown()
        }
    }

    // MARK: - Overlap rule

    @Test
    func openingDescendantOfOpenRootReturnsAncestorContext() async throws {
        try await withTemporaryWorkspace { root in
            let repoRoot = root.appendingPathComponent("repo")
            try Self.writeFixture(in: repoRoot)
            try write("// nested", to: "repo/sub/dir/Nested.swift", in: root)
            let manager = await Self.makeManager()

            let ancestorContext = try await manager.context(for: repoRoot)
            let descendantContext = try await manager.context(for: repoRoot.appendingPathComponent("sub/dir"))

            #expect(ancestorContext === descendantContext)
            #expect(await manager.state.roots == [repoRoot.standardizedFileURL])

            await manager.shutdown()
        }
    }

    @Test
    func openingAncestorOfOpenRootsThrowsOverlappingRootNamingConflictingChild() async throws {
        try await withTemporaryWorkspace { root in
            let repoRoot = root.appendingPathComponent("repo")
            try Self.writeFixture(in: repoRoot)
            let manager = await Self.makeManager()

            _ = try await manager.context(for: repoRoot)

            do {
                _ = try await manager.context(for: root)
                Issue.record("expected CodeContextError.overlappingRoot to be thrown")
            } catch CodeContextError.overlappingRoot(let conflictingChildren) {
                #expect(conflictingChildren.contains(repoRoot.standardizedFileURL.path))
            } catch {
                Issue.record("expected CodeContextError.overlappingRoot, got \(error)")
            }

            // The rejected ancestor open must not have registered anything for `root` itself.
            #expect(await manager.state.roots == [repoRoot.standardizedFileURL])

            await manager.shutdown()
        }
    }

    @Test
    func pathPrefixCheckDoesNotConfuseSiblingDirsSharingNamePrefix() async throws {
        try await withTemporaryWorkspace { root in
            let fooRoot = root.appendingPathComponent("foo")
            let fooBarRoot = root.appendingPathComponent("foo-bar")
            try Self.writeFixture(in: fooRoot)
            try Self.writeFixture(in: fooBarRoot)
            let manager = await Self.makeManager()

            let fooContext = try await manager.context(for: fooRoot)
            let fooBarContext = try await manager.context(for: fooBarRoot)

            #expect(fooContext !== fooBarContext)
            #expect(
                Set(await manager.state.roots) == [fooRoot.standardizedFileURL, fooBarRoot.standardizedFileURL]
            )

            await manager.shutdown()
        }
    }

    // MARK: - `context(containing:)`

    @Test
    func contextContainingResolvesViaAlreadyOpenRootFirst() async throws {
        try await withTemporaryWorkspace { root in
            let repoRoot = root.appendingPathComponent("repo")
            try Self.writeFixture(in: repoRoot)
            let manager = await Self.makeManager()
            let opened = try await manager.context(for: repoRoot)

            let resolved = try await manager.context(containing: repoRoot.appendingPathComponent("Fixture.swift"))

            #expect(resolved === opened)

            await manager.shutdown()
        }
    }

    @Test
    func contextContainingLazilyOpensGitRootWhenOpenIfNeeded() async throws {
        try await withTemporaryWorkspace { root in
            let repoRoot = root.appendingPathComponent("repo", isDirectory: true)
            try Self.makeGitDirRepo(at: repoRoot)
            try Self.writeFixture(in: repoRoot)
            let manager = await Self.makeManager()

            let resolved = try await manager.context(containing: repoRoot.appendingPathComponent("Fixture.swift"))

            #expect(resolved != nil)
            #expect(await manager.state.roots == [repoRoot.standardizedFileURL])

            await manager.shutdown()
        }
    }

    @Test
    func contextContainingReturnsNilWithoutOpeningWhenOpenIfNeededFalse() async throws {
        try await withTemporaryWorkspace { root in
            let repoRoot = root.appendingPathComponent("repo")
            try Self.makeGitDirRepo(at: repoRoot)
            try Self.writeFixture(in: repoRoot)
            let manager = await Self.makeManager()

            let resolved = try await manager.context(
                containing: repoRoot.appendingPathComponent("Fixture.swift"), openIfNeeded: false
            )

            #expect(resolved == nil)
            #expect(await manager.state.roots.isEmpty)
        }
    }

    @Test
    func contextContainingReturnsNilOutsideAnyRepo() async throws {
        try await withTemporaryWorkspace { root in
            try write("hello", to: "plain/file.txt", in: root)
            let manager = await Self.makeManager()

            let resolved = try await manager.context(containing: root.appendingPathComponent("plain/file.txt"))

            #expect(resolved == nil)
            #expect(await manager.state.roots.isEmpty)
        }
    }

    // MARK: - Failed `start()`

    @Test
    func failedStartLeavesManagerUnregisteredAndPropagatesError() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()

            // Remove the read permission of the root, so that the walk of `Reconciler.reconcile`
            // (`start()`'s first throwing step) cannot list the root and fails, as in the
            // `startResetsIsStartedOnFailureSoARetryActuallyStarts` setup of `CodeContextE2ETests`.
            // The walk skips a subdirectory that it cannot read, thus only the root makes it fail.
            try FileManager.default.setAttributes([.posixPermissions: unlistableDirectoryPermissions], ofItemAtPath: root.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path) }

            await #expect(throws: (any Error).self) {
                try await manager.context(for: root)
            }

            #expect(await manager.state.roots.isEmpty)

            // Restore access and retry: a buggy manager that left `root` registered (or stuck in
            // `inFlightOpens`) after the failure above would either silently no-op this second
            // call or hang it, instead of genuinely retrying.
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)

            let context = try await manager.context(for: root)
            await context.waitForFirstIndexPass()
            let status = await context.indexStatus()
            #expect(status.filesWalked > 0)
            #expect(await manager.state.roots == [root.standardizedFileURL])

            await manager.shutdown()
        }
    }

    // MARK: - Embedding layer off

    /// A manager with a `nil` embedder gives no embedder to each context that it creates. Thus the
    /// embedding layer of the context is off: `indexStatus()` gives `isEmbeddingEnabled` as
    /// `false`, and `searchCode(query:)` throws `CodeContextError.embeddingDisabled`.
    @Test
    func nilEmbedderTurnsTheEmbeddingLayerOffForEachContext() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager(embedder: nil)

            let context = try await manager.context(for: root)
            await context.waitForFirstIndexPass()

            let status = await context.indexStatus()
            #expect(!status.isEmbeddingEnabled)
            let searchError = await #expect(throws: CodeContextError.self) {
                try await context.searchCode(query: "fixtureSymbol")
            }
            #expect(Self.isEmbeddingDisabled(searchError))

            await manager.shutdown()
        }
    }

    // MARK: - `close` / `shutdown`

    @Test
    func closeStopsContextAndUpdatesState() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()
            _ = try await manager.context(for: root)
            #expect(await manager.state.roots == [root.standardizedFileURL])

            await manager.close(root: root)

            #expect(await manager.state.roots.isEmpty)

            // Re-opening after close must genuinely create a fresh, started context.
            let reopened = try await manager.context(for: root)
            await reopened.waitForFirstIndexPass()
            let status = await reopened.indexStatus()
            #expect(status.filesWalked > 0)

            await manager.shutdown()
        }
    }

    @Test
    func closeIsNoOpForUnknownRoot() async throws {
        try await withTemporaryWorkspace { root in
            let manager = await Self.makeManager()

            await manager.close(root: root)

            #expect(await manager.state.roots.isEmpty)
        }
    }

    @Test
    func shutdownClosesEveryOpenRoot() async throws {
        try await withTemporaryWorkspace { rootA in
            try await withTemporaryWorkspace { rootB in
                try Self.writeFixture(in: rootA)
                try Self.writeFixture(in: rootB)
                let manager = await Self.makeManager()

                _ = try await manager.context(for: rootA)
                _ = try await manager.context(for: rootB)
                #expect(await manager.state.roots.count == 2)

                await manager.shutdown()

                #expect(await manager.state.roots.isEmpty)
            }
        }
    }

    // MARK: - Index directory

    @Test
    func indexDirectoryClosurePutsTheIndexOutsideTheRoot() async throws {
        try await withTemporaryWorkspace { root in
            try await withTemporaryWorkspace { home in
                try Self.writeFixture(in: root)
                let indexDirectory = home.appendingPathComponent("code-context", isDirectory: true)
                let manager = await Self.makeManager(indexDirectory: { _ in indexDirectory })

                let context = try await manager.context(for: root)
                await context.waitForFirstIndexPass()

                #expect(FileManager.default.fileExists(atPath: indexDirectory.appendingPathComponent("kit.db").path))
                #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent(".code-context").path))
                #expect(await context.indexStatus().filesWalked > 0)

                await manager.shutdown()
            }
        }
    }

    // MARK: - `acquire` / `release`

    @Test
    func acquireTwiceSharesOneContextAndOnlyTheLastReleaseStopsIt() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()

            let first = try await manager.acquire(root: root)
            let second = try await manager.acquire(root: root)
            #expect(first === second)

            await manager.release(root: root)
            #expect(await manager.openContexts.count == 1)
            #expect(await manager.state.roots.count == 1)

            await manager.release(root: root)
            #expect(await manager.openContexts.isEmpty)
            #expect(await manager.state.roots.isEmpty)

            let reacquired = try await manager.acquire(root: root)
            #expect(reacquired !== first)
            await manager.shutdown()
        }
    }

    @Test
    func releaseWithoutALeaseIsANoOpAndDoesNotStopAContextOpenedWithContextFor() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()
            _ = try await manager.context(for: root)

            await manager.release(root: root)

            #expect(await manager.openContexts.count == 1)
            await manager.shutdown()
        }
    }

    @Test
    func aSymlinkToTheRootSharesTheContextOfTheRoot() async throws {
        try await withTemporaryWorkspace { parent in
            let root = parent.appendingPathComponent("real", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try Self.writeFixture(in: root)
            let link = parent.appendingPathComponent("link", isDirectory: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
            let manager = await Self.makeManager()

            let viaRoot = try await manager.acquire(root: root)
            let viaLink = try await manager.acquire(root: link)
            #expect(viaRoot === viaLink)
            #expect(CodeContextManager<FakeLanguageServerConnection>.rootKey(for: link) == viaRoot.rootDirectory)

            await manager.release(root: link)
            #expect(await manager.openContexts.count == 1)
            await manager.release(root: root)
            #expect(await manager.openContexts.isEmpty)
        }
    }

    @Test
    func concurrentAcquiresMakeOneContextAndCountTwoLeases() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let manager = await Self.makeManager()

            async let first = manager.acquire(root: root)
            async let second = manager.acquire(root: root)
            let (contextA, contextB) = try await (first, second)
            #expect(contextA === contextB)

            await manager.release(root: root)
            #expect(await manager.openContexts.count == 1)
            await manager.release(root: root)
            #expect(await manager.openContexts.isEmpty)
        }
    }

    @Test
    func acquireOfADescendantLeasesTheOpenAncestor() async throws {
        try await withTemporaryWorkspace { root in
            try Self.writeFixture(in: root)
            let child = root.appendingPathComponent("Sub", isDirectory: true)
            try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
            let manager = await Self.makeManager()

            let ancestor = try await manager.acquire(root: root)
            let viaChild = try await manager.acquire(root: child)
            #expect(ancestor === viaChild)

            await manager.release(root: root)
            #expect(await manager.openContexts.count == 1)
            await manager.release(root: child)
            #expect(await manager.openContexts.isEmpty)
        }
    }

    // MARK: - Auto-install injection

    /// Whether this test's PHP fixture can genuinely exercise the auto-install path: `npm` (the
    /// `intelephense` installer's `tool`) must be resolvable on `$PATH` so `ServerInstaller`'s own
    /// early `BinaryLookup.isOnPath(installer.tool)` gate passes and actually reaches (and can
    /// therefore be gated by) the injected `FakeInstallRunner`; and `intelephense` itself must be
    /// *absent* so the daemon genuinely lands `.notFound` rather than starting `.running`
    /// immediately because the machine running this test happens to already have it installed.
    /// Mirrors `CodeContextE2ETests.canExercisePHPAutoInstall`'s own `.enabled(if:)` gating: a
    /// genuine *skip* (not a vacuous pass) when the environment doesn't support the scenario.
    private static var canExercisePHPAutoInstall: Bool {
        BinaryLookup.isOnPath("npm") && !BinaryLookup.isOnPath("intelephense")
    }

    /// The `installRunner` injected into a `CodeContextManager` reaches the supervisor of *every*
    /// per-root `CodeContext` the manager builds — the seam that lets an auto-install integration
    /// test drive a manager (not just a bare `CodeContext`) against a scripted `FakeInstallRunner`.
    ///
    /// Opens *two* sibling PHP workspaces through the one manager. Each root is its own workspace,
    /// so the manager builds a separate `CodeContext` — and therefore a separate supervisor and
    /// `ServerInstaller` — per root, all sharing the single injected runner. Per root the fake
    /// runner (scripted to fail) is gated shut so the daemon parks observably at `.installing` the
    /// moment `context(for:)` returns (matching `CodeContextE2ETests`'s no-flicker pattern), then
    /// released so the failed install re-settles `.notFound`. The runner is asserted to have been
    /// invoked exactly once *per root* (twice total): each per-root context's own `ServerInstaller`
    /// drives the shared runner once (each installer's at-most-once guard is independent), so a
    /// count of two is precisely what proves the manager forwarded the injected runner to *every*
    /// per-root supervisor, not just the first. A manager that dropped `installRunner` instead of
    /// forwarding it would build the contexts with the default `ProcessInstallRunner`, leaving
    /// `invocations` empty (and potentially spawning a real `npm` install) for every root.
    ///
    /// The two roots are opened sequentially, not concurrently: `FakeInstallRunner`'s single shared
    /// gate preconditions against two concurrent gated calls (its at-most-once regression guard),
    /// so each root's gated install is fully driven back to `.notFound` before the next root opens.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), .enabled(if: CodeContextManagerTests.canExercisePHPAutoInstall, "gated on npm present and intelephense absent from $PATH"))
    func injectedInstallRunnerReachesEachPerRootContextSupervisor() async throws {
        try await withTemporaryWorkspace { root in
            let firstRoot = root.appendingPathComponent("alpha")
            let secondRoot = root.appendingPathComponent("beta")
            try write("{\"name\": \"fixture/alpha\"}", to: "alpha/composer.json", in: root)
            try write("{\"name\": \"fixture/beta\"}", to: "beta/composer.json", in: root)

            let runner = FakeInstallRunner()
            await runner.updateResult(.success(InstallRunResult(exitCode: 1, output: "boom")))

            let manager = await CodeContextManager<FakeLanguageServerConnection>(
                embedder: FakeEmbedder(vectorLength: 8),
                selection: unusedSelection,
                eventSource: FakeFileEventSource(),
                autoInstall: .withoutFailureRecord,
                installRunner: runner,
                connectionFactory: fakeConnectionFactory(pid: 1, processState: ProcessState())
            )

            // Open each sibling root in turn, driving its gated (scripted-to-fail) install from the
            // observable `.installing` park-point back to a re-settled `.notFound` before the next
            // root opens — see the docstring for why this must not run concurrently.
            for perRoot in [firstRoot, secondRoot] {
                await runner.closeGate()
                let context = try await manager.context(for: perRoot)
                // The first index pass has no LSP work, thus the closed gate does not block it.
                await context.waitForFirstIndexPass()

                // The manager forwarded the injected runner to *this* root's supervisor: its
                // intelephense daemon is already `.installing` (gated shut so it cannot yet resolve)
                // the moment the open returns.
                let statusesWhileInstalling = await context.lspStatus()
                #expect(statusesWhileInstalling.first { $0.command == "intelephense" }?.state == .installing)

                await runner.openGate()

                // Wait until the forced restart after the failed install gives `.notFound`
                // again. The wait has no timeout of its own: a timer would fail this test under
                // load, so the time limit of the test stops a wait that cannot end.
                try await waitUntil { await context.state.isReady }
                #expect(await context.lspStatus().first { $0.command == "intelephense" }?.state == .notFound)
            }

            // The injected runner was invoked once per opened root (twice total): each per-root
            // context's own `ServerInstaller` drove the shared runner exactly once, proving the
            // manager forwarded the runner to *every* per-root supervisor, not only the first.
            let invocations = await runner.invocations
            #expect(
                invocations.count == 2,
                "the injected runner must be invoked once per opened root, proving the manager forwarded it to each per-root supervisor"
            )

            await manager.shutdown()
        }
    }
}
