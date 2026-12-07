@testable import FoundationModelsCodeContext

extension Store {
    /// Reads the path of each `indexed_files` row, so a test can check which files the index holds.
    /// - Returns: The `file_path` of each row, in path order.
    /// - Throws: The error of the read.
    func indexedFilePaths() async throws -> [String] {
        try await read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT \(Schema.IndexedFiles.filePath) FROM \(Schema.IndexedFiles.table)
                    ORDER BY \(Schema.IndexedFiles.filePath)
                    """
            )
        }
    }
}
