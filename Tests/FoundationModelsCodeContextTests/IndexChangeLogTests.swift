import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the change log of the index (`Store.indexChanges`): the feed of
/// the `changes` subscription of the `codeContext` GraphQL endpoint.
///
/// Each id is the path of a file, relative to the workspace root. A worker
/// that writes the index of a file records the path in `changed`, and a
/// delete of the row of a file records the path in `removed`. The path is
/// also the key of the change: a reader gets the newest change of each file.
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

    /// The number of changes that a reader far behind misses. It is twice the 1024 changes that
    /// the default `ChangeLog.init(capacity:)` of FoundationModelsExtras keeps, so a log of a
    /// fixed capacity would have lost the cursor of the reader.
    private static let farBehindChangeCount = 2048

    /// The number of passes that change one file in the test of one entry for each file.
    private static let repeatedChangeCount = 3

    // MARK: - Resume

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aResumeAfterACursorGivesOnlyTheLaterChanges() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            await store.recordIndexedFiles([Self.fixtureFile])
            let start = try await store.indexChanges.cursor(for: .trusted)

            await store.recordIndexedFiles([Self.secondFixtureFile])

            #expect(try await Self.changes(after: start, in: store) == [ChangedIDs(changed: [Self.secondFixtureFile])])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCursorOfAnotherLogGivesResyncRequired() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            await store.recordIndexedFiles([Self.fixtureFile])
            let foreign = try await IndexChangeLog().cursor(for: .trusted)

            let error = await #expect(throws: GraphQLToolkitError.self) {
                try await Self.changes(after: foreign, in: store)
            }

            #expect(error?.code == GraphQLToolkitError.resyncRequired(reason: "").code)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aFileChangedManyTimesIsOneEntry() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let start = try await store.indexChanges.cursor(for: .trusted)

            for _ in 0..<Self.repeatedChangeCount {
                await store.recordIndexedFiles([Self.fixtureFile])
            }

            #expect(try await Self.changes(after: start, in: store) == [ChangedIDs(changed: [Self.fixtureFile])])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReaderFarBehindGetsTheNewestChangeOfEachPath() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let start = try await store.indexChanges.cursor(for: .trusted)

            for index in 0..<Self.farBehindChangeCount {
                let path = index.isMultiple(of: 2) ? Self.fixtureFile : Self.secondFixtureFile
                await store.recordIndexedFiles([path])
            }

            #expect(
                try await Self.changes(after: start, in: store)
                    == [ChangedIDs(changed: [Self.fixtureFile]), ChangedIDs(changed: [Self.secondFixtureFile])])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReaderFarBehindGetsTheDeleteOfAFile() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let start = try await store.indexChanges.cursor(for: .trusted)

            for _ in 0..<Self.farBehindChangeCount {
                await store.recordIndexedFiles([Self.fixtureFile])
            }
            try await store.deleteFile(filePath: Self.fixtureFile)

            #expect(try await Self.changes(after: start, in: store) == [ChangedIDs(removed: [Self.fixtureFile])])
        }
    }

    // MARK: - Delete

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDeleteOfAnIndexedFileRecordsThePathAsRemoved() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let start = try await store.indexChanges.cursor(for: .trusted)

            try await store.deleteFile(filePath: Self.fixtureFile)

            #expect(try await Self.firstChange(after: start, in: store) == ChangedIDs(removed: [Self.fixtureFile]))
        }
    }

    @Test
    func aDeleteOfAPathThatTheIndexDoesNotHoldRecordsNoChange() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            let start = try await store.indexChanges.cursor(for: .trusted)

            try await store.deleteFile(filePath: Self.fixtureFile)

            #expect(try await store.indexChanges.cursor(for: .trusted) == start)
        }
    }

    // MARK: - Reconcile

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aReconcileRecordsARowThatIsNotOnDiskAsRemoved() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let start = try await store.indexChanges.cursor(for: .trusted)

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
            let start = try await store.indexChanges.cursor(for: .trusted)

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
            let start = try await store.indexChanges.cursor(for: .trusted)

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

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aTreeSitterPassRecordsTheParsedFilesAsChangedInOneChange() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write(Self.fixtureSource, to: Self.fixtureFile, in: root)
            try write(Self.fixtureSource, to: Self.secondFixtureFile, in: root)
            _ = try await Reconciler.reconcile(store: store, rootDirectory: root)
            let start = try await store.indexChanges.cursor(for: .trusted)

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
            let start = try await store.indexChanges.cursor(for: .trusted)

            try await TreeSitterWorker.run(store: store, rootDirectory: root)

            #expect(try await store.indexChanges.cursor(for: .trusted) == start)
        }
    }

    // MARK: - LSP batch

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func anLSPBatchRecordsTheIndexedFilesAsChanged() async throws {
        try await withTemporaryWorkspace { root in
            let store = try Store(rootDirectory: root)
            try write(Self.fixtureSource, to: Self.fixtureFile, in: root)
            try await Self.markDirty(Self.fixtureFile, in: store)
            let connection = FakeLanguageServerConnection()
            await connection.setDocumentSymbolsResult(.success([]))
            let start = try await store.indexChanges.cursor(for: .trusted)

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
    /// requires that the cursor moved after `cursor`. The change log then
    /// keeps a change after `cursor`, and the stream gives it at once.
    ///
    /// - Parameters:
    ///   - cursor: The cursor to resume after.
    ///   - store: The index store.
    /// - Returns: The ids of the first change.
    /// - Throws: A failure of `#require` when no change follows `cursor`.
    private static func firstChange(after cursor: String, in store: Store) async throws -> ChangedIDs {
        try #require(try await store.indexChanges.cursor(for: .trusted) != cursor)
        var iterator = await store.indexChanges.changes(after: cursor, for: .trusted).makeAsyncIterator()
        return try #require(try await iterator.next()).event
    }

    /// Reads each change of the index after a cursor, up to the newest change.
    ///
    /// The read never waits for a live change: a live stream does not end, and a test with no
    /// change would wait for all time. Thus the read first requires that the newest cursor of the
    /// log is not `cursor`, so a call with no change after `cursor` fails instead of waiting. The
    /// read then ends at the change whose cursor is the newest cursor of the log, which the log
    /// gives at once.
    ///
    /// - Parameters:
    ///   - cursor: The cursor to resume after.
    ///   - store: The index store.
    /// - Returns: The ids of each change, in the order of the stream.
    /// - Throws: A failure of `#require` when no change follows `cursor`, or the error of the
    ///   stream, for example `RESYNC_REQUIRED`.
    private static func changes(after cursor: String, in store: Store) async throws -> [ChangedIDs] {
        let newest = try await store.indexChanges.cursor(for: .trusted)
        try #require(newest != cursor)
        var read: [ChangedIDs] = []
        for try await entry in await store.indexChanges.changes(after: cursor, for: .trusted) {
            read.append(entry.event)
            if entry.cursor == newest {
                break
            }
        }
        return read
    }
}
