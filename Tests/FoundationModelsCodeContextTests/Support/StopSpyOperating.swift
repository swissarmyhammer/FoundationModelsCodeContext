import Foundation
import FoundationModelsRanker

@testable import FoundationModelsCodeContext

/// A fake `CodeContextOperating` that counts each call of
/// `stopLanguageServers()`, for a test that proves whether the
/// `stopLanguageServers` mutation of the `codeContext` endpoint ran.
///
/// The fake has no workspace: each stop gives no server, and each other
/// operation that can throw throws ``StopSpyOperating/Unsupported``, because a
/// test of the stop calls none of them.
struct StopSpyOperating: CodeContextOperating {
    /// The error of each operation that the fake does not give.
    enum Unsupported: Error {
        /// The test called an operation that is not the stop.
        case notTheStop
    }

    /// The number of calls of `stopLanguageServers()`.
    let stops = Counter()

    /// Counts the call, and gives no server.
    ///
    /// - Returns: An empty list.
    func stopLanguageServers() async -> [ServerStatus] {
        await stops.increment()
        return []
    }

    /// Gives an index with no file.
    ///
    /// - Returns: ``IndexProgress/zero``.
    func indexStatus() async -> IndexProgress {
        .zero
    }

    /// Gives no server.
    ///
    /// - Returns: An empty list.
    func lspStatus() async -> [ServerStatus] {
        []
    }

    /// Gives the position as it is given.
    ///
    /// - Parameters:
    ///   - filePath: The file, which the fake ignores.
    ///   - line: The line.
    ///   - character: The column, or `nil` for the column 0.
    ///   - symbol: The symbol, which the fake ignores.
    /// - Returns: The line and the column.
    func resolvePosition(filePath: String, line: Int, character: Int?, symbol: String?) async -> ResolvedPosition {
        ResolvedPosition(line: line, character: character ?? .zero)
    }

    /// Throws: the fake detects no project.
    func detectProjects() async throws -> [DetectedProject] {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake starts no server.
    func startLanguageServers() async throws -> [ServerStatus] {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func rebuildIndex(layer: RebuildLayer) async throws -> RebuildIndexResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func getSymbol(query: String, maxResults: Int) async throws -> GetSymbolResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func searchSymbol(query: String, kind: SymbolMetaType?, maxResults: Int) async throws -> [SearchSymbolMatch] {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func listSymbols(file: String) async throws -> ListSymbolsResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func allSymbols() async throws -> [SymbolLocation] {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func isIndexed(file: String) async throws -> Bool {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func callGraph(of symbol: String, direction: CallGraphDirection, maxDepth: Int) async throws -> CallGraph {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func blastRadius(file: String, symbol: String?, maxHops: Int) async throws -> BlastRadius {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func blastRadius(scope: DiagnosticsScope, maxHops: Int) async throws -> BlastRadius {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func blastRadius(paths: [String], maxHops: Int) async throws -> BlastRadius {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no file.
    func grepCode(
        pattern: String, languages: [String], filePattern: String?, maxResults: Int
    ) async throws -> GrepCodeResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func searchCode(query: String, topK: Int, weights: SignalWeights) async throws -> SearchCodeResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no index.
    func findDuplicates(
        file: String?, minSimilarity: Double, minChunkBytes: Int, maxPerChunk: Int
    ) async throws -> FindDuplicatesResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no file.
    func queryAST(language: String, query: String, options: QueryASTOptions) async throws -> QueryASTResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func definition(filePath: String, line: Int, character: Int, includeSource: Bool) async throws -> DefinitionResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func typeDefinition(
        filePath: String, line: Int, character: Int, includeSource: Bool
    ) async throws -> DefinitionResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func hover(filePath: String, line: Int, character: Int) async throws -> HoverResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func references(
        filePath: String, line: Int, character: Int, includeDeclaration: Bool, maxResults: Int?
    ) async throws -> ReferencesResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func implementations(
        filePath: String, line: Int, character: Int, includeSource: Bool, maxResults: Int
    ) async throws -> ImplementationsResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func codeActions(
        filePath: String,
        startLine: Int,
        startCharacter: Int,
        endLine: Int,
        endCharacter: Int,
        diagnostics: [Diagnostic],
        only: [String]?
    ) async throws -> CodeActionsResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func renameEdits(filePath: String, line: Int, character: Int, newName: String) async throws -> RenameEditsResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func inboundCalls(filePath: String, line: Int, character: Int) async throws -> InboundCallsResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func workspaceSymbols(query: String) async throws -> WorkspaceSymbolsResult {
        throw Unsupported.notTheStop
    }

    /// Throws: the fake has no server.
    func diagnostics(
        scope: DiagnosticsScope,
        severity: DiagnosticSeverity,
        includeDependents: Bool,
        settleWindow: Duration,
        hardTimeout: Duration,
        perReportCap: Int
    ) async throws -> DiagnosticsReport {
        throw Unsupported.notTheStop
    }
}
