import Foundation
import FoundationModelsExtras
import GRDB

/// The per-file, per-layer indexing state tracked in `indexed_files`.
///
/// `markIndexed(filePath:layer:)` flips one of these flags to `true` when
/// its worker finishes a file; `markDirty(filePath:...)` resets all three
/// to `false` for a new or changed file.
public enum IndexLayer: Sendable, Hashable {
    /// The tree-sitter parse layer (`ts_indexed`).
    case treeSitter

    /// The LSP-derived symbol layer (`lsp_indexed`).
    case lsp

    /// The embedding layer (`embedded`).
    case embedding

    /// This layer's `indexed_files` dirty-flag column name, internal rather
    /// than `private`/`fileprivate` so `IndexAdmin` can reuse it instead of
    /// duplicating the layer-to-column mapping.
    ///
    /// A `switch`, not a `[IndexLayer: String]` dictionary: this mapping is
    /// closed (three cases, all colocated with this type) and never crosses
    /// a type or module boundary, so an exhaustive switch is the safer
    /// choice — the compiler rejects a missing arm at build time, whereas a
    /// dictionary lookup only fails at run time (via `!` force-unwrap, or
    /// silently via `??`/`Optional` if the `!` is later "fixed" away). This
    /// is the deliberate, final answer for every enum-to-related-value
    /// mapping in this file and `IndexAdmin` (`RebuildLayer.indexLayers`,
    /// `IndexAdmin.indexStatus`'s per-layer counting) — please don't
    /// re-litigate switch-vs-dictionary here again.
    var column: String {
        switch self {
        case .treeSitter:
            return Schema.IndexedFiles.tsIndexed
        case .lsp:
            return Schema.IndexedFiles.lspIndexed
        case .embedding:
            return Schema.IndexedFiles.embedded
        }
    }
}

/// Thread-safe monotonic write-generation counter for one `Store`.
///
/// A plain lock-guarded class rather than a stored `var` on `Store` itself:
/// `Store` claims plain (non-`@unchecked`) `Sendable` conformance, which
/// requires every one of its stored properties to be an immutable `let` of
/// `Sendable` type — this type is the `let`-held box for the one piece of
/// mutable state the generation counter needs. Matches the
/// `PendingRequestTable`/`BoundedTailBuffer` pattern in the `LSP` module:
/// `@unchecked Sendable` is safe
/// here because every access goes through `lock`.
private final class GenerationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    /// The counter's current value.
    var current: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    /// Atomically increments the counter by one.
    func bump() {
        lock.lock()
        defer { lock.unlock() }
        value += 1
    }
}

/// GRDB-backed SQLite store for one workspace's `.code-context/kit.db`.
///
/// Owns the `DatabasePool`, runs schema migrations on open, and exposes the
/// per-layer dirty-flag bookkeeping (`indexed_files.ts_indexed/lsp_indexed/
/// embedded`) that the tree-sitter, LSP, and embedding workers drain. See
/// plan.md "The index (SQLite, Rust-derived schema — owned by us)".
///
/// `DatabasePool` is itself a thread-safe GRDB type (concurrent readers,
/// one serialized writer), so `Store` needs no additional actor isolation
/// — it is a plain `Sendable` reference type, safe to share across the
/// workers that `CodeContext` owns.
public final class Store: Sendable {
    /// Workspace root this store was opened for.
    public let rootDirectory: URL

    /// The directory of `kit.db`: the one given to `init`, else `<rootDirectory>/.code-context`.
    public let indexDirectory: URL

    /// `<indexDirectory>/kit.db`.
    public let databaseURL: URL

    private let dbPool: DatabasePool

    /// The time that the writer waits for the lock of another connection to `kit.db` before it
    /// fails with `SQLITE_BUSY`. It is the wait that GRDB gives each reader of a pool.
    private static let writerBusyTimeoutSeconds: TimeInterval = 10

    private let generationCounter = GenerationCounter()

    /// The change log of the index: the feed of the `changes` subscription of the `codeContext`
    /// GraphQL endpoint.
    ///
    /// Each id is the path of a file, relative to the workspace root. A worker that indexes files
    /// records their paths in `changed` with `recordIndexedFiles(_:)`, one change for each pass
    /// or batch. `deleteFile(filePath:)` records the path in `removed` when a row was deleted.
    /// The index does not tell a new file from a changed file, thus `added` stays empty.
    ///
    /// The path is also the key of the change (`IndexChangeLog`): a reader that is behind gets the
    /// newest change of each file, and no number of changes bounds how far behind it can be.
    let indexChanges = IndexChangeLog()

    /// Opens (creating if necessary) the store for `rootDirectory`.
    ///
    /// Bootstraps the index directory with a self-`.gitignore` (`*`, so the
    /// index directory never needs an entry in the workspace's own
    /// `.gitignore`), opens a GRDB `DatabasePool` at `kit.db` — WAL mode,
    /// which `DatabasePool` configures automatically — and runs all
    /// migrations synchronously, so the store is fully ready to use as
    /// soon as `init` returns.
    ///
    /// The open and each write wait up to `writerBusyTimeoutSeconds` for the
    /// lock of another connection to the same database, for example of an
    /// earlier store of the root that still closes, or of another process.
    ///
    /// - Parameters:
    ///   - rootDirectory: The workspace root to open or create the store for.
    ///   - indexDirectory: The directory of `kit.db`, created if missing. `nil`
    ///     gives `<rootDirectory>/.code-context`. A host gives another directory
    ///     to keep the index out of the workspace, for example when the
    ///     workspace is in a synced folder. A directory inside the workspace
    ///     with another name than `.code-context` gets walked like any other.
    /// - Throws: `CodeContextError.storage` if the directory can't be
    ///   created, the database can't be opened, or migrations fail.
    public init(rootDirectory: URL, indexDirectory: URL? = nil) throws {
        self.rootDirectory = rootDirectory
        let directory = indexDirectory ?? rootDirectory.appendingPathComponent(".code-context", isDirectory: true)
        self.indexDirectory = directory
        databaseURL = directory.appendingPathComponent("kit.db", isDirectory: false)

        do {
            try Self.bootstrapIndexDirectory(at: directory)
        } catch {
            throw CodeContextError.storage("failed to bootstrap \(directory.path): \(error.localizedDescription)")
        }

        let pool: DatabasePool
        do {
            var configuration = Configuration()
            configuration.busyMode = .timeout(Self.writerBusyTimeoutSeconds)
            pool = try DatabasePool(path: databaseURL.path, configuration: configuration)
        } catch {
            throw CodeContextError.storage("failed to open \(databaseURL.path): \(error.localizedDescription)")
        }

        do {
            try Migrations.migrator.migrate(pool)
        } catch {
            throw CodeContextError.storage("migration failed for \(databaseURL.path): \(error.localizedDescription)")
        }

        dbPool = pool
    }

    /// Creates `.code-context/` if missing and (re)writes its
    /// self-`.gitignore` (`*`) so the index directory is never committed,
    /// independent of the enclosing repo's own ignore rules.
    private static func bootstrapIndexDirectory(at directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let gitignoreURL = directory.appendingPathComponent(".gitignore", isDirectory: false)
        try "*\n".write(to: gitignoreURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Generic access

    /// Runs `block` against a read-only connection from the pool.
    ///
    /// Exposed as an escape hatch for subsystems (walker, tree-sitter/LSP
    /// workers, search) that need direct query access to tables this type
    /// doesn't otherwise wrap, beyond the dirty-flag helpers below.
    ///
    /// - Parameter block: The closure to execute against a read-only
    ///   connection.
    /// - Returns: The value returned by `block`.
    /// - Throws: Rethrows any error thrown by `block`, or
    ///   `CodeContextError.storage` if the database operation itself fails.
    public func read<T: Sendable>(_ block: @escaping @Sendable (Database) throws -> T) async throws -> T {
        try await withDbAccess(dbPool.read, block)
    }

    /// Runs `block` in a write transaction; see `read(_:)` for API details.
    ///
    /// A successful call also bumps `generation` by one — unconditionally,
    /// not scoped to writes that touch `ts_chunks` specifically. A single
    /// choke point here means every future write path (this file's or a
    /// caller's own `store.write { ... }` block) automatically keeps
    /// `generation` correct, with no risk of a new call site forgetting to
    /// bump it; the cost is that `SearchCorpus` occasionally reloads its
    /// cache after a write that didn't actually change `ts_chunks`, which is
    /// cheap and safe compared to a missed invalidation.
    ///
    /// - Parameter block: The closure to execute in a write transaction.
    /// - Returns: The value returned by `block`.
    /// - Throws: Rethrows any error thrown by `block`, or
    ///   `CodeContextError.storage` if the database operation itself fails.
    public func write<T: Sendable>(_ block: @escaping @Sendable (Database) throws -> T) async throws -> T {
        let result = try await withDbAccess(dbPool.write, block)
        generationCounter.bump()
        return result
    }

    /// The store's current write generation.
    ///
    /// Starts at `0` and increases by one on every successful `write(_:)`
    /// call (see that method's doc comment). Callers that cache data derived
    /// from a `write(_:)`-guarded table — `SearchCorpus`'s chunk/embedding
    /// matrix — record the generation their cache was built at and compare
    /// it against this property on every use, reloading only when it has
    /// advanced, so a just-finished write is picked up by the very next
    /// read with no explicit invalidation call and no process restart.
    public var generation: Int { generationCounter.current }

    /// Runs `block` via `dbPoolMethod` — `dbPool.read` or `dbPool.write`,
    /// which share this exact signature — translating any failure that
    /// isn't already a `CodeContextError` into `CodeContextError.storage`.
    ///
    /// Shared by `read(_:)` and `write(_:)`, which are otherwise identical
    /// and differ only in which `DatabasePool` method they hand off to.
    private func withDbAccess<T: Sendable>(
        _ dbPoolMethod: (@Sendable (Database) throws -> T) async throws -> T,
        _ block: @escaping @Sendable (Database) throws -> T
    ) async throws -> T {
        do {
            return try await dbPoolMethod(block)
        } catch let error as CodeContextError {
            throw error
        } catch let error as DatabaseError {
            throw CodeContextError.storage(error.localizedDescription, sqliteResultCode: error.extendedResultCode.rawValue)
        } catch {
            throw CodeContextError.storage(error.localizedDescription)
        }
    }

    // MARK: - Dirty-flag lifecycle (indexed_files)

    /// Upserts `filePath`'s `indexed_files` row and resets all three
    /// per-layer flags (`ts_indexed`, `lsp_indexed`, `embedded`) to dirty
    /// (`false`).
    ///
    /// This is the reconcile-time action for both new and changed files
    /// (port of `startup_cleanup`'s "changed → mark all layers dirty, new
    /// → INSERT dirty"); deleted files instead get their row `DELETE`d,
    /// which cascades to their chunks/symbols/edges.
    ///
    /// - Parameters:
    ///   - filePath: The file's workspace-relative path, the table's
    ///     primary key.
    ///   - contentHash: The file's current content hash, recorded for
    ///     change detection on the next reconcile.
    ///   - fileSize: The file's current size in bytes.
    ///   - lastSeenAt: When the file was last observed by the walker;
    ///     defaults to now.
    /// - Throws: `CodeContextError.storage` if the upsert fails.
    public func markDirty(
        filePath: String,
        contentHash: Data,
        fileSize: Int64,
        lastSeenAt: Date = Date()
    ) async throws {
        try await write { db in
            try db.execute(
                sql: """
                    INSERT INTO \(Schema.IndexedFiles.table)
                        (\(Schema.IndexedFiles.filePath), \(Schema.IndexedFiles.contentHash), \
                         \(Schema.IndexedFiles.fileSize), \(Schema.IndexedFiles.lastSeenAt), \
                         \(Schema.IndexedFiles.tsIndexed), \(Schema.IndexedFiles.lspIndexed), \(Schema.IndexedFiles.embedded))
                    VALUES (?, ?, ?, ?, 0, 0, 0)
                    ON CONFLICT(\(Schema.IndexedFiles.filePath)) DO UPDATE SET
                        \(Schema.IndexedFiles.contentHash) = excluded.\(Schema.IndexedFiles.contentHash),
                        \(Schema.IndexedFiles.fileSize) = excluded.\(Schema.IndexedFiles.fileSize),
                        \(Schema.IndexedFiles.lastSeenAt) = excluded.\(Schema.IndexedFiles.lastSeenAt),
                        \(Schema.IndexedFiles.tsIndexed) = 0,
                        \(Schema.IndexedFiles.lspIndexed) = 0,
                        \(Schema.IndexedFiles.embedded) = 0
                    """,
                arguments: [filePath, contentHash, fileSize, lastSeenAt]
            )
        }
    }

    /// Deletes `filePath`'s `indexed_files` row, cascading to its chunks,
    /// symbols, and call edges via the table's foreign keys, and records the
    /// path in `removed` of one change of `indexChanges` when a row was
    /// deleted.
    ///
    /// This is the delete-time counterpart to
    /// `markDirty(filePath:contentHash:fileSize:lastSeenAt:)`: `Watcher`
    /// calls it for a live filesystem-delete event, so the same `DELETE`
    /// SQL isn't duplicated at each call site that needs to remove a file
    /// from the index.
    ///
    /// - Parameter filePath: The file's workspace-relative path to remove.
    /// - Throws: `CodeContextError.storage` if the delete fails.
    public func deleteFile(filePath: String) async throws {
        try await deleteRows(where: "\(Schema.IndexedFiles.filePath) = ?", arguments: [filePath])
    }

    /// Deletes the `indexed_files` row of `path` and each row below `path`, as
    /// for a folder, cascading to their chunks, symbols and call edges, and
    /// records the deleted paths in `removed` of one change of `indexChanges`.
    ///
    /// The watcher calls this for a path that is not on disk at its flush: the
    /// path was a file or a folder, and the event does not tell which.
    /// - Parameter path: The workspace-relative path of a file or a folder.
    /// - Throws: `CodeContextError.storage` if the delete fails.
    func deleteFiles(atOrBelow path: String) async throws {
        let below = Schema.IndexedFiles.rows(below: path)
        try await deleteRows(
            where: "\(Schema.IndexedFiles.filePath) = ? OR (\(below.sql))",
            arguments: StatementArguments([path]) + below.arguments
        )
    }

    /// Deletes the `indexed_files` row of each path of `filePaths`, cascading to
    /// their chunks, symbols and call edges, and records the deleted paths in
    /// `removed` of one change of `indexChanges`.
    ///
    /// The reconcile calls this for the rows whose files are not on disk. The
    /// paths go to SQLite as one JSON array, so a long list does not exceed the
    /// limit of bind parameters of one statement.
    /// - Parameter filePaths: The workspace-relative paths of the files. An
    ///   empty list deletes nothing and records no change.
    /// - Throws: `CodeContextError.storage` if the delete fails, or the error of
    ///   the encode of the paths.
    func deleteFiles(filePaths: [String]) async throws {
        guard !filePaths.isEmpty else {
            return
        }
        let pathArray = String(decoding: try JSONEncoder().encode(filePaths), as: UTF8.self)
        try await deleteRows(
            where: "\(Schema.IndexedFiles.filePath) IN (SELECT value FROM json_each(?))",
            arguments: [pathArray]
        )
    }

    /// Deletes each `indexed_files` row that `condition` matches, cascading to
    /// their chunks, symbols and call edges, and records the deleted paths in
    /// `removed` of one change of `indexChanges` when a row was deleted.
    ///
    /// This is the one delete-and-record path that `deleteFile(filePath:)`,
    /// `deleteFiles(atOrBelow:)` and `deleteFiles(filePaths:)` share, so the
    /// change log records a removal the same way for each of them.
    /// - Parameters:
    ///   - condition: The SQL condition of the `WHERE` clause that picks the rows.
    ///   - arguments: The arguments of the placeholders in `condition`.
    /// - Throws: `CodeContextError.storage` if the delete fails.
    private func deleteRows(where condition: String, arguments: StatementArguments) async throws {
        let deletedPaths = try await write { db in
            try String.fetchAll(
                db,
                sql: """
                    DELETE FROM \(Schema.IndexedFiles.table)
                    WHERE \(condition)
                    RETURNING \(Schema.IndexedFiles.filePath)
                    """,
                arguments: arguments
            )
        }
        if !deletedPaths.isEmpty {
            await indexChanges.append(ChangedIDs(removed: deletedPaths))
        }
    }

    /// Records the files that a worker indexed in one pass or one batch as one change of
    /// `indexChanges`, with each path in `changed`.
    ///
    /// - Parameter filePaths: The workspace-relative paths of the indexed files. An empty list
    ///   records no change.
    func recordIndexedFiles(_ filePaths: [String]) async {
        guard !filePaths.isEmpty else {
            return
        }
        await indexChanges.append(ChangedIDs(changed: filePaths))
    }

    /// File paths still awaiting tree-sitter indexing (`ts_indexed = 0`),
    /// for the tree-sitter worker to drain.
    ///
    /// - Returns: The dirty file paths, in path order.
    /// - Throws: `CodeContextError.storage` if the query fails.
    public func drainTsDirty() async throws -> [String] {
        try await drainDirty(column: IndexLayer.treeSitter.column)
    }

    /// File paths still awaiting LSP indexing (`lsp_indexed = 0`), for the
    /// LSP worker to drain.
    ///
    /// - Returns: The dirty file paths, in path order.
    /// - Throws: `CodeContextError.storage` if the query fails.
    public func drainLspDirty() async throws -> [String] {
        try await drainDirty(column: IndexLayer.lsp.column)
    }

    /// File paths still awaiting embedding (`embedded = 0`), for the
    /// embedding worker to drain.
    ///
    /// - Returns: The dirty file paths, in path order.
    /// - Throws: `CodeContextError.storage` if the query fails.
    public func drainEmbeddingDirty() async throws -> [String] {
        try await drainDirty(column: IndexLayer.embedding.column)
    }

    /// Tells if one or more files wait for `layer`.
    ///
    /// The query stops at the first dirty file, thus it is cheap also for a
    /// large index. The idle index loop calls it to find if a pass has work.
    ///
    /// - Parameter layer: The layer whose dirty flag to examine.
    /// - Returns: `true` when one or more files have the flag of `layer` at
    ///   `0`.
    /// - Throws: `CodeContextError.storage` if the query fails.
    func hasDirtyFile(layer: IndexLayer) async throws -> Bool {
        try await read { db in
            try Bool.fetchOne(
                db,
                sql: "SELECT EXISTS (SELECT 1 FROM \(Schema.IndexedFiles.table) WHERE \(layer.column) = 0)"
            ) ?? false
        }
    }

    /// Tells if the index has a row for a file.
    ///
    /// A file has a row from its first sight by the walker or the watcher,
    /// before a layer indexes it, until it leaves the index.
    ///
    /// - Parameter filePath: The file's workspace-relative path.
    /// - Returns: `true` when `indexed_files` has a row for `filePath`.
    /// - Throws: `CodeContextError.storage` if the query fails.
    func isIndexed(filePath: String) async throws -> Bool {
        try await read { db in try Schema.IndexedFiles.hasRow(db: db, filePath: filePath) }
    }

    /// Runs the shared query behind `drainTsDirty()`, `drainLspDirty()`, and
    /// `drainEmbeddingDirty()`, which differ only in which dirty-flag
    /// `column` they check.
    ///
    /// - Parameter column: The `indexed_files` dirty-flag column to filter
    ///   on (`= 0`).
    /// - Returns: The dirty file paths, in path order.
    /// - Throws: `CodeContextError.storage` if the query fails.
    private func drainDirty(column: String) async throws -> [String] {
        try await read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT \(Schema.IndexedFiles.filePath) FROM \(Schema.IndexedFiles.table) \
                    WHERE \(column) = 0 ORDER BY \(Schema.IndexedFiles.filePath)
                    """
            )
        }
    }

    /// Marks `filePath` as done for `layer`, flipping its flag to `true`.
    ///
    /// - Parameters:
    ///   - filePath: The file's workspace-relative path.
    ///   - layer: Which layer's flag to flip.
    /// - Throws: `CodeContextError.storage` if the update fails.
    public func markIndexed(filePath: String, layer: IndexLayer) async throws {
        try await write { db in
            try db.execute(
                sql: "UPDATE \(Schema.IndexedFiles.table) SET \(layer.column) = 1 WHERE \(Schema.IndexedFiles.filePath) = ?",
                arguments: [filePath]
            )
        }
    }

    /// Resets `layer`'s flag to dirty (`false`) for every currently tracked
    /// file, so the next `drainTsDirty()`/`drainLspDirty()`/
    /// `drainEmbeddingDirty()` call for that layer picks up the whole
    /// index.
    ///
    /// Unlike `markDirty(filePath:contentHash:fileSize:lastSeenAt:)` — which
    /// dirties all three layers for one specific file, as part of
    /// reconciling that file's changed content — this resets exactly one
    /// layer's column, across every file, without touching the other two
    /// layers or any file's `content_hash`/`file_size`. It is the bulk,
    /// admin-triggered counterpart `IndexAdmin.rebuildIndex` uses instead of
    /// duplicating layer-to-column knowledge outside `Store`.
    ///
    /// - Parameter layer: The layer to mark dirty for every file.
    /// - Returns: The number of files updated — every row in
    ///   `indexed_files`, since the `UPDATE` carries no `WHERE` clause.
    /// - Throws: `CodeContextError.storage` if the update fails.
    public func markAllDirty(layer: IndexLayer) async throws -> Int {
        try await write { db in
            try db.execute(sql: "UPDATE \(Schema.IndexedFiles.table) SET \(layer.column) = 0")
            return db.changesCount
        }
    }

    // MARK: - meta (embedder dimension, embed-text version)

    private static let embedderDimensionKey = "embedder_dimension"

    /// The `meta` key of the version of the embed-text rules.
    private static let embeddingTextVersionKey = "embedding_text_version"

    /// The embed-text version of an index that has no recorded version: the
    /// rules before the version was recorded.
    private static let unrecordedEmbeddingTextVersion = 0

    /// The embedder dimension recorded the last time chunks were embedded,
    /// or `nil` if none has been recorded yet.
    ///
    /// Callers compare this against the length of the first vector that the
    /// current embedder returns (`PooledEmbedding` declares no length); a
    /// mismatch means every chunk must be treated as un-embedded and
    /// re-embedded (see plan.md "Embeddings").
    ///
    /// - Returns: The recorded dimension, or `nil` if none has been set.
    /// - Throws: `CodeContextError.storage` if the query fails.
    public func embedderDimension() async throws -> Int? {
        try await metaInteger(forKey: Self.embedderDimensionKey)
    }

    /// Records the embedder dimension currently in use.
    ///
    /// - Parameter dimension: The embedder dimension to record.
    /// - Throws: `CodeContextError.storage` if the upsert fails.
    public func setEmbedderDimension(_ dimension: Int) async throws {
        try await setMetaInteger(dimension, forKey: Self.embedderDimensionKey)
    }

    /// The version of the embed-text rules that made the stored embed texts
    /// and embeddings (see `Chunker.embeddingTextVersion`).
    ///
    /// An index with no recorded version gives 0: the rules before the
    /// version was recorded, when each chunk embedded its full text.
    ///
    /// - Returns: The recorded version, or 0 if none has been set.
    /// - Throws: `CodeContextError.storage` if the query fails.
    public func embeddingTextVersion() async throws -> Int {
        try await metaInteger(forKey: Self.embeddingTextVersionKey) ?? Self.unrecordedEmbeddingTextVersion
    }

    /// Records the version of the embed-text rules of the index.
    ///
    /// - Parameter version: The embed-text version to record.
    /// - Throws: `CodeContextError.storage` if the upsert fails.
    public func setEmbeddingTextVersion(_ version: Int) async throws {
        try await setMetaInteger(version, forKey: Self.embeddingTextVersionKey)
    }

    /// Reads the integer value of `key` in `meta`.
    ///
    /// - Parameter key: The `meta` key.
    /// - Returns: The value, or `nil` when `key` has no row or its value is
    ///   not an integer.
    /// - Throws: `CodeContextError.storage` if the query fails.
    private func metaInteger(forKey key: String) async throws -> Int? {
        try await read { db in
            try String.fetchOne(
                db,
                sql: "SELECT \(Schema.Meta.value) FROM \(Schema.Meta.table) WHERE \(Schema.Meta.key) = ?",
                arguments: [key]
            ).flatMap(Int.init)
        }
    }

    /// Records `value` as the value of `key` in `meta`.
    ///
    /// - Parameters:
    ///   - value: The value to record.
    ///   - key: The `meta` key.
    /// - Throws: `CodeContextError.storage` if the upsert fails.
    private func setMetaInteger(_ value: Int, forKey key: String) async throws {
        try await write { db in
            try db.execute(
                sql: """
                    INSERT INTO \(Schema.Meta.table) (\(Schema.Meta.key), \(Schema.Meta.value)) VALUES (?, ?)
                    ON CONFLICT(\(Schema.Meta.key)) DO UPDATE SET \(Schema.Meta.value) = excluded.\(Schema.Meta.value)
                    """,
                arguments: [key, String(value)]
            )
        }
    }
}

extension Schema.IndexedFiles {
    /// The SQL condition of the rows below a folder: each `file_path` that
    /// starts with the folder path and `/`.
    ///
    /// The condition is a range of `file_path`, not a `LIKE`: a folder name
    /// can hold `%` or `_`. Each path below `folder` sorts from `folder/` up to
    /// `folder0`, because `0` is the byte after `/`.
    /// - Parameter folderPath: The workspace-relative path of the folder.
    /// - Returns: The condition, and its two arguments.
    static func rows(below folderPath: String) -> (sql: String, arguments: StatementArguments) {
        ("\(filePath) >= ? AND \(filePath) < ?", [folderPath + "/", folderPath + "0"])
    }

    /// Tells if `indexed_files` has a row for a file.
    ///
    /// The one query of a row's existence: `Store.isIndexed(filePath:)` runs
    /// it in a read, and the LSP index worker runs it inside its write
    /// transaction.
    /// - Parameters:
    ///   - db: The database connection to query.
    ///   - filePath: The file's workspace-relative path.
    /// - Returns: `true` when `indexed_files` has a row for `filePath`.
    /// - Throws: Rethrows any error the query throws.
    static func hasRow(db: Database, filePath: String) throws -> Bool {
        try Bool.fetchOne(
            db,
            sql: "SELECT EXISTS (SELECT 1 FROM \(table) WHERE \(Self.filePath) = ?)",
            arguments: [filePath]
        ) ?? false
    }
}
