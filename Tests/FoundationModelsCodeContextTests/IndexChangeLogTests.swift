import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the change log of the index (`Store.indexChanges`): the feed of
/// the `changes` subscription of the `codeContext` GraphQL endpoint.
///
/// Each id is the path of a file, relative to the workspace root. A worker
/// that writes the index of a file records the path in `changed`, and a
/// delete of the row of a file records the path in `removed`.
struct IndexChangeLogTests {
    // MARK: - Constants

    /// The fixture file of each test.
    private static let fixtureFile = "Sample.swift"

    /// The second fixture file of the tree-sitter pass test.
    private static let secondFixtureFile = "Other.swift"

    /// The folder of the folder reconcile test, relative to the workspace root.
    private static let fixtureFolder = "Folder"

    /// The text of each fixture file.
    private static let fixtureSource = "func topLevel() {}\n"

    // MARK: - Delete

    @Test
    func aDeleteOfAnIndexedFileRecordsThePathAsRemoved() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let start = await store.indexChanges.cursor

            try await store.deleteFile(filePath: Self.fixtureFile)

            #expect(try await Self.firstChange(after: start, in: store) == ChangedIDs(removed: [Self.fixtureFile]))
        }
    }

    @Test
    func aDeleteOfAPathThatTheIndexDoesNotHoldRecordsNoChange() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let start = await store.indexChanges.cursor

            try await store.deleteFile(filePath: Self.fixtureFile)

            #expect(await store.indexChanges.cursor == start)
        }
    }

    // MARK: - Reconcile

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReconcileRecordsARowThatIsNotOnDiskAsRemoved() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let start = await store.indexChanges.cursor

            _ = try await Reconciler.reconcile(store: store, rootDirectory: root)

            #expect(try await Self.firstChange(after: start, in: store) == ChangedIDs(removed: [Self.fixtureFile]))
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReconcileRecordsEachRowThatIsNotOnDiskInOneChange() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            try await Self.markDirty(Self.secondFixtureFile, in: store)
            let start = await store.indexChanges.cursor

            _ = try await Reconciler.reconcile(store: store, rootDirectory: root)

            #expect(
                Set(try await Self.firstChange(after: start, in: store).removed)
                    == [Self.fixtureFile, Self.secondFixtureFile])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aFolderReconcileRecordsARowThatIsNotOnDiskAsRemoved() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let removedFile = Self.fixtureFolder + "/" + Self.fixtureFile
            try write(Self.fixtureSource, to: Self.fixtureFolder + "/" + Self.secondFixtureFile, in: root)
            try await Self.markDirty(removedFile, in: store)
            let start = await store.indexChanges.cursor

            _ = try await Reconciler.reconcile(
                store: store,
                rootDirectory: root,
                folderPath: Self.fixtureFolder,
                filter: PathFilter(rootDirectory: root)
            )

            #expect(try await Self.firstChange(after: start, in: store) == ChangedIDs(removed: [removedFile]))
        }
    }

    // MARK: - Tree-sitter pass

    @Test
    func aTreeSitterPassRecordsTheParsedFilesAsChangedInOneChange() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write(Self.fixtureSource, to: Self.fixtureFile, in: root)
            try write(Self.fixtureSource, to: Self.secondFixtureFile, in: root)
            _ = try await Reconciler.reconcile(store: store, rootDirectory: root)
            let start = await store.indexChanges.cursor

            try await TreeSitterWorker.run(store: store, rootDirectory: root)

            #expect(
                try await Self.firstChange(after: start, in: store)
                    == ChangedIDs(changed: [Self.secondFixtureFile, Self.fixtureFile]))
        }
    }

    @Test
    func aTreeSitterPassWithNoDirtyFileRecordsNoChange() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let start = await store.indexChanges.cursor

            try await TreeSitterWorker.run(store: store, rootDirectory: root)

            #expect(await store.indexChanges.cursor == start)
        }
    }

    // MARK: - LSP batch

    @Test
    func anLSPBatchRecordsTheIndexedFilesAsChanged() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write(Self.fixtureSource, to: Self.fixtureFile, in: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let connection = FakeLanguageServerConnection()
            await connection.setDocumentSymbolsResult(.success([]))
            let start = await store.indexChanges.cursor

            try await LSPIndexWorker<FakeLanguageServerConnection>.drainBatch(
                store: store,
                rootDirectory: root,
                pathFilter: SharedPathFilter(rootDirectory: root),
                extensions: ["swift"],
                session: LspSession(connection: connection, languageID: "swift")
            )

            #expect(try await Self.firstChange(after: start, in: store) == ChangedIDs(changed: [Self.fixtureFile]))
        }
    }

    // MARK: - Helpers

    /// Marks one file dirty in the index, with a hash from its path.
    ///
    /// - Parameters:
    ///   - relativePath: The path of the file, relative to the workspace root.
    ///   - store: The index store.
    /// - Throws: The error of the store.
    private static func markDirty(_ relativePath: String, in store: Store) async throws {
        try await store.markDirty(filePath: relativePath, contentHash: Data(relativePath.utf8), fileSize: 1)
    }

    /// Reads the first change of the index after a cursor.
    ///
    /// The read never waits for a live change: a live stream does not end, and
    /// a test with no change would wait for all time. Thus the read first
    /// requires that the cursor moved after `cursor`. The change is then in
    /// the replay buffer of the change log, and the stream gives it at once.
    ///
    /// - Parameters:
    ///   - cursor: The cursor to resume after.
    ///   - store: The index store.
    /// - Returns: The ids of the first change.
    /// - Throws: A failure of `#require` when no change follows `cursor`.
    private static func firstChange(after cursor: String, in store: Store) async throws -> ChangedIDs {
        try #require(await store.indexChanges.cursor != cursor)
        var iterator = await store.indexChanges.changes(after: cursor).makeAsyncIterator()
        return try #require(try await iterator.next()).event
    }
}
