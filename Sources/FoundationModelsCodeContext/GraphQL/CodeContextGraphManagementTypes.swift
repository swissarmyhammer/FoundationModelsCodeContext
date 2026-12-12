import Foundation
import Graphiti

// The object types, the enums and the input of the management part of the
// `codeContext` endpoint: the queries `projects`, `status` and
// `lspStatus`, and the mutations `startLsp`,
// `stopLsp` and `rebuildIndex`.

// MARK: - Projects

/// The `Project` object: one project that the detection found, the result of
/// the tool operation `detect projects`.
struct CodeContextGraphProject: Sendable {
    /// The path of a project at the root of the session folder: the current
    /// directory of POSIX path resolution, because the relative path of the
    /// root itself is empty.
    static let rootPath = "."

    /// The name of the language of the project, for example `swift`.
    let language: String

    /// The folder of the project, relative to the session folder, or
    /// ``rootPath`` for the session folder itself.
    let path: String

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// Makes the object of a detected project.
    ///
    /// - Parameters:
    ///   - project: The project of the detection.
    ///   - resolver: The resolver of the edges.
    init(_ project: DetectedProject, resolver: CodeContextGraphResolver) {
        language = project.language
        path = resolver.root.relativePath(of: project.directory) ?? Self.rootPath
        self.resolver = resolver
    }

    /// Resolves `Project.languageServer`.
    ///
    /// - Returns: The managed server of the language of the project, or `nil`
    ///   when the language has no server or the workspace manages none.
    func languageServer(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async -> CodeContextGraphLanguageServer? {
        await resolver.languageServer(ofLanguage: language)
    }
}

// MARK: - Language servers

/// The `LanguageServerState` enum: the lifecycle state of a language server,
/// one value for each case of `LSPDaemonState`.
enum CodeContextGraphLanguageServerState: String, Codable, CaseIterable, Sendable {
    /// The server never started, or a stop ended it.
    case notStarted = "NOT_STARTED"

    /// The binary of the server is on no search path.
    case notFound = "NOT_FOUND"

    /// The install of the missing binary runs.
    case installing = "INSTALLING"

    /// The process started, and the handshake runs.
    case starting = "STARTING"

    /// The server runs and passed its handshake.
    case running = "RUNNING"

    /// The server exited, did not spawn, or failed its handshake.
    case failed = "FAILED"

    /// A graceful shutdown runs.
    case shuttingDown = "SHUTTING_DOWN"
}

/// The state of a language server. Each case carries only the values that
/// belong to it, so a pid exists only for a running server, and a reason and
/// a count of failures only for a failed one.
enum CodeContextGraphServerState: Sendable, Equatable {
    /// The server never started, or a stop ended it.
    case notStarted

    /// The binary of the server is on no search path.
    case notFound

    /// The install of the missing binary runs.
    case installing

    /// The process started, and the handshake runs.
    case starting

    /// The server runs and passed its handshake.
    ///
    /// - Parameter pid: The process id of the server.
    case running(pid: Int)

    /// The server exited, did not spawn, or failed its handshake.
    ///
    /// - Parameters:
    ///   - error: The reason of the last failure.
    ///   - attempts: The number of failures in a row.
    case failed(error: String, attempts: Int)

    /// A graceful shutdown runs.
    case shuttingDown

    /// Makes the state of a daemon state.
    ///
    /// - Parameter state: The state of the daemon.
    init(_ state: LSPDaemonState) {
        switch state {
        case .notStarted:
            self = .notStarted
        case .notFound:
            self = .notFound
        case .installing:
            self = .installing
        case .starting:
            self = .starting
        case .running(let pid):
            self = .running(pid: Int(pid))
        case .failed(let reason, let attempts):
            self = .failed(error: reason, attempts: attempts)
        case .shuttingDown:
            self = .shuttingDown
        }
    }

    /// The lifecycle state, the value of the GraphQL enum.
    var state: CodeContextGraphLanguageServerState {
        switch self {
        case .notStarted:
            return .notStarted
        case .notFound:
            return .notFound
        case .installing:
            return .installing
        case .starting:
            return .starting
        case .running:
            return .running
        case .failed:
            return .failed
        case .shuttingDown:
            return .shuttingDown
        }
    }

    /// The process id of a running server, or `nil` in each other case.
    var pid: Int? {
        guard case .running(let pid) = self else { return nil }
        return pid
    }

    /// The reason of the last failure of a failed server, or `nil` in each
    /// other case.
    var error: String? {
        guard case .failed(let error, _) = self else { return nil }
        return error
    }

    /// The number of failures in a row of a failed server, or `nil` in each
    /// other case.
    var attempts: Int? {
        guard case .failed(_, let attempts) = self else { return nil }
        return attempts
    }
}

/// The `LanguageServer` object: one language server that the workspace
/// manages, from the result of the tool operation `get lsp_status`.
struct CodeContextGraphLanguageServer: Sendable {
    /// The command of the server, for example `rust-analyzer`.
    let command: String

    /// The names of the languages whose module names this server, in the
    /// order of the registry.
    let languages: [String]

    /// The state of the server.
    let serverState: CodeContextGraphServerState

    /// The resolver of the edges.
    let resolver: CodeContextGraphResolver

    /// The lifecycle state.
    var state: CodeContextGraphLanguageServerState {
        serverState.state
    }

    /// The process id of a running server, or `nil`.
    var pid: Int? {
        serverState.pid
    }

    /// The reason of the last failure of a failed server, or `nil`.
    var error: String? {
        serverState.error
    }

    /// The number of failures in a row of a failed server, or `nil`.
    var attempts: Int? {
        serverState.attempts
    }

    /// Makes the object of the status of a server.
    ///
    /// - Parameters:
    ///   - status: The status of the server.
    ///   - resolver: The resolver of the edges.
    init(_ status: ServerStatus, resolver: CodeContextGraphResolver) {
        command = status.command
        languages = Languages.all.filter { module in module.languageServer?.command == status.command }.map { module in
            module.name
        }
        serverState = CodeContextGraphServerState(status.state)
        self.resolver = resolver
    }

    /// Resolves `LanguageServer.projects`.
    ///
    /// - Returns: Each detected project of a language of the server.
    /// - Throws: The error of the detection.
    func projects(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> [CodeContextGraphProject] {
        try await resolver.detectedProjects().filter { project in languages.contains(project.language) }
    }
}

// MARK: - Index status

/// The `IndexStatus` object: the progress of the index, the result of the
/// tool operation `get status`.
struct CodeContextGraphIndexStatus: Sendable {
    /// The number of files that the walk found.
    let filesWalked: Int

    /// The number of files that the tree-sitter layer indexed.
    let filesParsed: Int

    /// The number of files that the embedding layer indexed.
    let filesEmbedded: Int

    /// The number of files that the language-server layer indexed.
    let filesLspIndexed: Int

    /// The number of files that no running server can index now.
    let filesLspUnavailable: Int

    /// Whether the embedding layer is on.
    let isEmbeddingEnabled: Bool

    /// Whether each layer caught up with the walk.
    let isDrained: Bool

    /// Makes the object of a progress snapshot.
    ///
    /// - Parameter progress: The progress of the index.
    init(_ progress: IndexProgress) {
        filesWalked = progress.filesWalked
        filesParsed = progress.filesParsed
        filesEmbedded = progress.filesEmbedded
        filesLspIndexed = progress.filesLspIndexed
        filesLspUnavailable = progress.filesLspUnavailable
        isEmbeddingEnabled = progress.isEmbeddingEnabled
        isDrained = progress.isDrained
    }
}

// MARK: - Rebuild

/// The `RebuildLayer` enum: the layers that `rebuildIndex` can reset, one
/// value for each case of `RebuildLayer`.
enum CodeContextGraphRebuildLayer: String, Codable, CaseIterable, Sendable {
    /// The tree-sitter layer.
    case treeSitter = "TREE_SITTER"

    /// The language-server layer.
    case lsp = "LSP"

    /// The embedding layer.
    case embedding = "EMBEDDING"

    /// Each layer.
    case all = "ALL"

    /// The layer of the engine.
    var layer: RebuildLayer {
        switch self {
        case .treeSitter:
            return .treeSitter
        case .lsp:
            return .lsp
        case .embedding:
            return .embedding
        case .all:
            return .all
        }
    }
}

/// The `RebuildIndexInput` input: the parameter of the tool operation
/// `rebuild index`.
struct CodeContextGraphRebuildIndexInput: Codable, Sendable {
    /// The layer of `rebuildIndex` when the input gives none: each layer, so
    /// that a rebuild that names no layer rebuilds the whole index.
    static let defaultLayer = CodeContextGraphRebuildLayer.all

    /// The layer to rebuild.
    let layer: CodeContextGraphRebuildLayer
}

/// The arguments of `Mutation.rebuildIndex`.
struct CodeContextGraphRebuildIndexArguments: Codable, Sendable {
    /// The input of the mutation.
    let input: CodeContextGraphRebuildIndexInput
}

/// The arguments of a field that gives one page and takes nothing else, for
/// example `Query.projects`.
struct CodeContextGraphPageArguments: Codable, Sendable {
    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?
}
