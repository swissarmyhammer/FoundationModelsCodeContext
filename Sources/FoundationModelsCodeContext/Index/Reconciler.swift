import Foundation
import GRDB

/// Statistics from one `Reconciler.reconcile(store:rootDirectory:)` pass.
///
/// Port of `cleanup.rs`'s `CleanupStats`.
public struct CleanupStats: Sendable, Equatable {
    /// Total number of non-ignored, indexable files found on disk.
    public let walked: Int

    /// Files on disk that were not yet in `indexed_files` and have been
    /// inserted dirty.
    public let added: Int

    /// Files whose content hash differs from the stored one and have been
    /// marked dirty.
    public let changed: Int

    /// Files that were in `indexed_files` but no longer exist on disk, and
    /// have been deleted (cascading to their chunks/symbols/edges).
    public let removed: Int

    /// Entries that the walk could not examine: a directory that it could not
    /// list, an entry whose type it could not read, and a file that it could
    /// not read. The reconcile keeps each row at or below these paths.
    public let skipped: Int
}

/// Reconciles a workspace's `indexed_files` table against the files
/// actually on disk.
///
/// Port of `cleanup.rs::startup_cleanup`: walks and hashes the workspace
/// with `Walker`, then for every difference between disk and the database:
/// - on disk but not in the database → `Store.markDirty` (insert, dirty)
/// - in the database with a changed hash → `Store.markDirty` (update,
///   dirty)
/// - in the database but no longer on disk, or now ignored by `PathFilter`
///   → `DELETE`, cascading to chunks/symbols/edges via the existing foreign
///   keys
///
/// The reconcile does not delete a row at or below a path that the walk could
/// not examine (for example a directory with a temporary permission error):
/// the walk does not know if those files are on disk.
///
/// Intended to run once at startup (leader only) before the indexing
/// workers begin, and safe to re-run at any time — an unchanged tree
/// produces `added`/`changed`/`removed` all zero.
public enum Reconciler {
    /// Walks `rootDirectory` and reconciles it against `store`'s
    /// `indexed_files` table.
    ///
    /// - Parameters:
    ///   - store: The workspace's index store to reconcile against.
    ///   - rootDirectory: The workspace root to walk; should match the
    ///     directory `store` was opened for, so relative paths line up
    ///     with `indexed_files.file_path`.
    /// - Returns: Counts of files walked, added, changed, removed, and of the
    ///   entries that the walk skipped.
    /// - Throws: Rethrows `Walker.walk`'s filesystem errors (the walk throws
    ///   only when it cannot list the root), or `CodeContextError.storage`
    ///   from `store`'s database operations.
    public static func reconcile(store: Store, rootDirectory: URL) async throws -> CleanupStats {
        try await reconcile(store: store, rootDirectory: rootDirectory, readEntryType: Walker.entryType(at:))
    }

    /// Walks `rootDirectory` with `readEntryType` and reconciles it against
    /// `store`'s `indexed_files` table.
    ///
    /// The public `reconcile(store:rootDirectory:)` calls this function with
    /// `Walker.entryType(at:)`. A test gives a reader that fails for one
    /// entry, to make an entry whose type the walk cannot read.
    /// - Parameters:
    ///   - store: The workspace's index store to reconcile against.
    ///   - rootDirectory: The workspace root to walk.
    ///   - readEntryType: Reads the type of each entry of the walk.
    /// - Returns: Counts of files walked, added, changed, removed, and of the
    ///   entries that the walk skipped.
    /// - Throws: The errors of `reconcile(store:rootDirectory:)`.
    static func reconcile(
        store: Store,
        rootDirectory: URL,
        readEntryType: @escaping Walker.EntryTypeReader
    ) async throws -> CleanupStats {
        let walk = try await Walker.walk(rootDirectory: rootDirectory, readEntryType: readEntryType)
        return try await apply(walk, to: try await loadExistingHashes(store: store, below: nil), store: store)
    }

    /// Walks one folder below the workspace root and reconciles the files below it against
    /// `store`'s `indexed_files` table. The rows of the other files stay as they are.
    ///
    /// The watcher calls this function for a folder event: a folder that was moved into the tree
    /// gives no event for each file in it. The walk of the folder reads only the rule files in the
    /// folder, thus `filter` (the filter of the workspace, with the rules of each ancestor) decides
    /// each file that the walk finds.
    /// - Parameters:
    ///   - store: The workspace's index store to reconcile against.
    ///   - rootDirectory: The workspace root.
    ///   - folderPath: The path of the folder, relative to the root. It is not empty.
    ///   - filter: The path filter of the workspace.
    /// - Returns: Counts of the files below the folder that the walk found, added, changed and
    ///   removed, and of the entries that the walk skipped.
    /// - Throws: The errors of `reconcile(store:rootDirectory:)`. The walk throws when it cannot
    ///   list the folder.
    static func reconcile(store: Store, rootDirectory: URL, folderPath: String, filter: PathFilter) async throws -> CleanupStats {
        let folderWalk = try await Walker.walk(rootDirectory: rootDirectory.appendingPathComponent(folderPath))
        let prefix = folderPath + "/"
        let files = folderWalk.files
            .map { HashedFile(relativePath: prefix + $0.relativePath, contentHash: $0.contentHash, fileSize: $0.fileSize) }
            .filter { file in !filter.isIgnored(relativeComponents: file.relativePath.split(separator: "/").map(String.init), isDirectory: false) }
        let walk = HashedWalk(files: files, unexaminedPaths: folderWalk.unexaminedPaths.map { prefix + $0 })
        return try await apply(walk, to: try await loadExistingHashes(store: store, below: folderPath), store: store)
    }

    /// Applies each difference between a walk and the stored hashes of the same paths: it deletes
    /// the rows that are not on disk and marks dirty the files that are new or changed.
    /// - Parameters:
    ///   - walk: The hashed files of the walk, and the paths that it could not examine.
    ///   - existingHashes: The stored hash of each row that the walk covers.
    ///   - store: The workspace's index store.
    /// - Returns: The counts of the reconcile.
    /// - Throws: `CodeContextError.storage` from `store`'s database operations.
    private static func apply(_ walk: HashedWalk, to existingHashes: [String: Data], store: Store) async throws -> CleanupStats {
        let diskFiles = walk.files
        let diskByPath = Dictionary(uniqueKeysWithValues: diskFiles.map { ($0.relativePath, $0) })

        let removedPaths = Array(existingHashes.keys.filter { diskByPath[$0] == nil && !walk.isUnexamined($0) })
        try await deleteRows(filePaths: removedPaths, store: store)

        var addedCount = 0
        var changedCount = 0
        for diskFile in diskFiles {
            let storedHash = existingHashes[diskFile.relativePath]
            guard storedHash == nil || storedHash != diskFile.contentHash else {
                continue
            }
            try await store.markDirty(
                filePath: diskFile.relativePath,
                contentHash: diskFile.contentHash,
                fileSize: diskFile.fileSize
            )
            if storedHash == nil {
                addedCount += 1
            } else {
                changedCount += 1
            }
        }

        return CleanupStats(
            walked: diskFiles.count,
            added: addedCount,
            changed: changedCount,
            removed: removedPaths.count,
            skipped: walk.unexaminedPaths.count
        )
    }

    /// Loads the `indexed_files.file_path` → `content_hash` pairs currently
    /// stored, for comparison against the disk walk.
    /// - Parameters:
    ///   - store: The workspace's index store.
    ///   - folderPath: The relative path of a folder, to load only the rows
    ///     below it, or `nil` to load each row.
    /// - Returns: The stored hash of each loaded row.
    private static func loadExistingHashes(store: Store, below folderPath: String?) async throws -> [String: Data] {
        let selection = "SELECT \(Schema.IndexedFiles.filePath), \(Schema.IndexedFiles.contentHash) FROM \(Schema.IndexedFiles.table)"
        let range = folderPath.map(Schema.IndexedFiles.rows(below:))
        return try await store.read { db in
            let rows: [Row]
            if let range {
                rows = try Row.fetchAll(db, sql: selection + " WHERE " + range.sql, arguments: range.arguments)
            } else {
                rows = try Row.fetchAll(db, sql: selection)
            }
            var hashes: [String: Data] = [:]
            for row in rows {
                let path: String = row[Schema.IndexedFiles.filePath]
                let hash: Data = row[Schema.IndexedFiles.contentHash]
                hashes[path] = hash
            }
            return hashes
        }
    }

    /// Deletes `indexed_files` rows for `filePaths`, cascading to their
    /// chunks/symbols/edges.
    private static func deleteRows(filePaths: [String], store: Store) async throws {
        guard !filePaths.isEmpty else {
            return
        }
        try await store.write { db in
            for filePath in filePaths {
                try db.execute(
                    sql: "DELETE FROM \(Schema.IndexedFiles.table) WHERE \(Schema.IndexedFiles.filePath) = ?",
                    arguments: [filePath]
                )
            }
        }
    }
}
