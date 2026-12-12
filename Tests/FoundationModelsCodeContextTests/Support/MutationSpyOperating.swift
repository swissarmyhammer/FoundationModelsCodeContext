import Foundation
import FoundationModelsRanker

@testable import FoundationModelsCodeContext

/// A fake `CodeContextOperating` that counts each call of the operation of
/// each mutation of the `codeContext` endpoint (`stopLanguageServers()`,
/// `startLanguageServers()` and `rebuildIndex(layer:)`), for a test that
/// proves whether a mutation ran, and each call of any operation, for a test
/// that proves that a document reached no resolver.
///
/// The fake has no workspace: each stop gives no server, and each other
/// operation that can throw throws ``MutationSpyOperating/Unsupported``, the
/// start and the rebuild after they count the call, because a test of a
/// mutation reads only whether its operation was called.
struct MutationSpyOperating: CodeContextOperating {
    /// The error of each operation that the fake does not give.
    enum Unsupported: Error {
        /// The test called an operation whose result the fake does not give.
        case notGiven
    }

    /// The session folder of the fake: the temporary folder. The fake has no
    /// workspace there.
    let rootDirectory = URL(fileURLWithPath: NSTemporaryDirectory())

    /// The number of calls of `stopLanguageServers()`.
    let stops = Counter()

    /// The number of calls of `startLanguageServers()`.
    let starts = Counter()

    /// The number of calls of `rebuildIndex(layer:)`.
    let rebuilds = Counter()

    /// The number of calls of each operation, each mutation included: each
    /// resolver of the endpoint calls one operation, thus `0` means that no
    /// resolver ran.
    let calls = Counter()

    /// Counts the call, and gives no server.
    ///
    /// - Returns: An empty list.
    func stopLanguageServers() async -> [ServerStatus] {
        await calls.increment()
        await stops.increment()
        return []
    }

    /// Counts the call, and gives an index with no file.
    ///
    /// - Returns: ``IndexProgress/zero``.
    func indexStatus() async -> IndexProgress {
        await calls.increment()
        return .zero
    }

    /// Counts the call, and gives no server.
    ///
    /// - Returns: An empty list.
    func lspStatus() async -> [ServerStatus] {
        await calls.increment()
        return []
    }

    /// Counts the call, and gives the position as it is given.
    ///
    /// - Parameters:
    ///   - filePath: The file, which the fake ignores.
    ///   - line: The line.
    ///   - character: The column, or `nil` for the column 0.
    ///   - symbol: The symbol, which the fake ignores.
    /// - Returns: The line and the column.
    func resolvePosition(filePath: String, line: Int, character: Int?, symbol: String?) async -> ResolvedPosition {
        await calls.increment()
        return ResolvedPosition(line: line, character: character ?? .zero)
    }

    /// Counts the call, and throws: the fake detects no project.
    func detectProjects() async throws -> [DetectedProject] {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call as a start, and throws: the fake starts no server.
    func startLanguageServers() async throws -> [ServerStatus] {
        await calls.increment()
        await starts.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call as a rebuild, and throws: the fake has no index.
    func rebuildIndex(layer: RebuildLayer) async throws -> RebuildIndexResult {
        await calls.increment()
        await rebuilds.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func getSymbol(query: String, maxResults: Int) async throws -> GetSymbolResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func searchSymbol(query: String, kind: SymbolMetaType?, maxResults: Int) async throws -> [SearchSymbolMatch] {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func listSymbols(file: String) async throws -> ListSymbolsResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func allSymbols() async throws -> [SymbolLocation] {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func isIndexed(file: String) async throws -> Bool {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func callGraph(of symbol: String, direction: CallGraphDirection, maxDepth: Int) async throws -> CallGraph {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func blastRadius(file: String, symbol: String?, maxHops: Int) async throws -> BlastRadius {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func blastRadius(scope: DiagnosticsScope, maxHops: Int) async throws -> BlastRadius {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func blastRadius(paths: [String], maxHops: Int) async throws -> BlastRadius {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no file.
    func grepCode(
        pattern: String, languages: [String], filePattern: String?, maxResults: Int
    ) async throws -> GrepCodeResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func searchCode(query: String, topK: Int, weights: SignalWeights) async throws -> SearchCodeResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no index.
    func findDuplicates(
        file: String?, minSimilarity: Double, minChunkBytes: Int, maxPerChunk: Int
    ) async throws -> FindDuplicatesResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no file.
    func queryAST(language: String, query: String, options: QueryASTOptions) async throws -> QueryASTResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func definition(filePath: String, line: Int, character: Int, includeSource: Bool) async throws -> DefinitionResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func typeDefinition(
        filePath: String, line: Int, character: Int, includeSource: Bool
    ) async throws -> DefinitionResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func hover(filePath: String, line: Int, character: Int) async throws -> HoverResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func references(
        filePath: String, line: Int, character: Int, includeDeclaration: Bool, maxResults: Int?
    ) async throws -> ReferencesResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func implementations(
        filePath: String, line: Int, character: Int, includeSource: Bool, maxResults: Int
    ) async throws -> ImplementationsResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func codeActions(
        filePath: String,
        startLine: Int,
        startCharacter: Int,
        endLine: Int,
        endCharacter: Int,
        diagnostics: [Diagnostic],
        only: [String]?
    ) async throws -> CodeActionsResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func renameEdits(filePath: String, line: Int, character: Int, newName: String) async throws -> RenameEditsResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func inboundCalls(filePath: String, line: Int, character: Int) async throws -> InboundCallsResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func workspaceSymbols(query: String) async throws -> WorkspaceSymbolsResult {
        await calls.increment()
        throw Unsupported.notGiven
    }

    /// Counts the call, and throws: the fake has no server.
    func diagnostics(
        scope: DiagnosticsScope,
        severity: DiagnosticSeverity,
        includeDependents: Bool,
        settleWindow: Duration,
        hardTimeout: Duration,
        perReportCap: Int
    ) async throws -> DiagnosticsReport {
        await calls.increment()
        throw Unsupported.notGiven
    }
}
