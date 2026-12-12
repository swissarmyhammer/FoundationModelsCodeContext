import FoundationModelsExtras
import Graphiti

// The resolvers of the management part of the `codeContext` endpoint: the
// queries `projects`, `status` and `lspStatus`, and the mutations
// `startLsp`, `stopLsp` and `rebuildIndex`. Each one
// makes the engine call of its tool operation, through the `run` of that
// operation, so that a field and its operation are one action.

extension CodeContextGraphResolver {
    /// Resolves `Query.projects`: the tool operation `detect projects`.
    ///
    /// - Parameter arguments: The page.
    /// - Returns: One page of the projects that the detection finds, in the
    ///   order of the detection, with their count.
    /// - Throws: The error of the walk of the file tree, and `PageError` for
    ///   a size below 1 or a text that is not a cursor of the list.
    func projects(
        context _: CodeContextGraphContext, arguments: CodeContextGraphPageArguments
    ) async throws -> Page<CodeContextGraphProject> {
        try DetectProjectsOperation.page(
            of: try await DetectProjectsOperation.run(on: operating), first: arguments.first, after: arguments.after
        ).map { project in CodeContextGraphProject(project, resolver: self) }
    }

    /// Resolves `Query.status`: the tool operation `get status`.
    ///
    /// - Returns: The progress of the index.
    func status(context _: CodeContextGraphContext, arguments _: NoArguments) async -> CodeContextGraphIndexStatus {
        CodeContextGraphIndexStatus(await GetStatusOperation.run(on: operating))
    }

    /// Resolves `Query.lspStatus`: the tool operation `get lsp_status`.
    ///
    /// - Returns: Each managed language server.
    func lspStatus(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async -> [CodeContextGraphLanguageServer] {
        languageServers(of: await GetLspStatusOperation.run(on: operating))
    }

    /// Resolves `Mutation.startLsp`: the tool operation
    /// `start lsp`.
    ///
    /// - Returns: Each managed language server after the start.
    /// - Throws: The project detection error of the start.
    func startLsp(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> [CodeContextGraphLanguageServer] {
        languageServers(of: try await StartLspOperation.run(on: operating))
    }

    /// Resolves `Mutation.stopLsp`: the tool operation
    /// `stop lsp`.
    ///
    /// - Returns: Each managed language server after the stop.
    func stopLsp(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async -> [CodeContextGraphLanguageServer] {
        languageServers(of: await StopLspOperation.run(on: operating))
    }

    /// Resolves `Mutation.rebuildIndex`: the tool operation `rebuild index`.
    ///
    /// The rebuild waits for an index pass that started after it, thus the
    /// status after it shows the files of the layer indexed again.
    ///
    /// - Parameter arguments: The layer to rebuild.
    /// - Returns: The progress of the index after the rebuild.
    /// - Throws: The storage error of the rebuild, and `CancellationError`.
    func rebuildIndex(
        context _: CodeContextGraphContext, arguments: CodeContextGraphRebuildIndexArguments
    ) async throws -> CodeContextGraphIndexStatus {
        try await RebuildIndexOperation.run(layer: arguments.input.layer.layer, on: operating)
        return CodeContextGraphIndexStatus(await GetStatusOperation.run(on: operating))
    }

    /// Gives each project that the detection finds, through the tool
    /// operation `detect projects`.
    ///
    /// - Returns: The projects, in the order of the detection.
    /// - Throws: The error of the walk of the file tree.
    func detectedProjects() async throws -> [CodeContextGraphProject] {
        try await DetectProjectsOperation.run(on: operating).map { project in
            CodeContextGraphProject(project, resolver: self)
        }
    }

    /// Gives the managed server of a language.
    ///
    /// - Parameter language: The name of the language, for example `rust`.
    /// - Returns: The server whose command the module of the language names,
    ///   or `nil` when the language has no server or the workspace does not
    ///   manage it.
    func languageServer(ofLanguage language: String) async -> CodeContextGraphLanguageServer? {
        guard let command = Languages.all.first(where: { module in module.name == language })?.languageServer?.command
        else {
            return nil
        }
        return languageServers(of: await GetLspStatusOperation.run(on: operating)).first { server in
            server.command == command
        }
    }

    /// Gives the graph object of each server status.
    ///
    /// - Parameter statuses: The statuses of the servers.
    /// - Returns: The servers, in the order of the statuses.
    private func languageServers(of statuses: [ServerStatus]) -> [CodeContextGraphLanguageServer] {
        statuses.map { status in CodeContextGraphLanguageServer(status, resolver: self) }
    }
}
