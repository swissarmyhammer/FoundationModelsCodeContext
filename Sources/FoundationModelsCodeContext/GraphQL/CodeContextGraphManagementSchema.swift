import FoundationModelsExtras
import Graphiti

/// The schema of the management part of the `codeContext` endpoint: the
/// `Project`, `LanguageServer` and `IndexStatus` types, the
/// `LanguageServerState` and `RebuildLayer` enums, the `RebuildIndexInput`
/// input, the root queries `projects`, `status` and `lspStatus`, and
/// the mutations `startLsp`, `stopLsp` and
/// `rebuildIndex`.
///
/// Each field makes the engine call of one tool operation: `projects` is
/// `detect projects`, `status` is `get status`, `lspStatus` is
/// `get lsp_status`, `startLsp` is `start lsp`,
/// `stopLsp` is `stop lsp`, and `rebuildIndex` is
/// `rebuild index`.
enum CodeContextGraphManagementSchema {
    /// A field of the `Query` or the `Mutation` type of the endpoint.
    typealias RootField = FieldComponent<CodeContextGraphResolver, CodeContextGraphContext>

    /// The description of a list of the language servers.
    private static let serversDescription = "Each language server that the workspace manages, as its state is now."

    /// The types, the enums and the input of the management part.
    ///
    /// - Returns: The types.
    @TypeComponentBuilder<CodeContextGraphResolver, CodeContextGraphContext>
    static func types() -> [CodeContextGraphPaging.SchemaType] {
        Enum(CodeContextGraphLanguageServerState.self, as: "LanguageServerState") {
            Value(.notStarted).description("The server never started, or a stop ended it.")
            Value(.notFound).description("The binary of the server is on no search path.")
            Value(.installing).description("The install of the missing binary runs.")
            Value(.starting).description("The process started, and the handshake runs.")
            Value(.running).description("The server runs and passed its handshake.")
            Value(.failed).description("The server exited, did not spawn, or failed its handshake.")
            Value(.shuttingDown).description("A graceful shutdown runs.")
        }
        .description("The lifecycle state of a language server.")
        Type(CodeContextGraphLanguageServer.self, as: "LanguageServer") {
            Field("command", at: \.command).description("The command of the server, for example rust-analyzer.")
            Field("languages", at: \.languages).description("The names of the languages that the server reads.")
            Field("state", at: \.state).description("The lifecycle state of the server.")
            Field("pid", at: \.pid).description("The process id of a running server, or null.")
            Field("error", at: \.error).description("The reason of the last failure of a failed server, or null.")
            Field("attempts", at: \.attempts)
                .description("The number of failures in a row of a failed server, or null.")
            Field("projects", at: CodeContextGraphLanguageServer.projects)
                .description("Each detected project of a language of the server.")
        }
        .description("One language server that the workspace manages.")
        Type(CodeContextGraphProject.self, as: "Project") {
            Field("language", at: \.language).description("The name of the language of the project, for example swift.")
            Field("path", at: \.path)
                .description(
                    "The folder of the marker file of the project, relative to the session folder, or "
                        + "\(CodeContextGraphProject.rootPath) for the session folder itself.")
            Field("languageServer", at: CodeContextGraphProject.languageServer)
                .description(
                    "The language server of the language of the project, or null when the language has no server "
                        + "or the workspace does not manage it.")
        }
        .description("One project of the session folder: a folder with the marker file of a language.")
        CodeContextGraphPaging.pageType(of: CodeContextGraphProject.self, named: "Project")
        Type(CodeContextGraphIndexStatus.self, as: "IndexStatus") {
            Field("filesWalked", at: \.filesWalked).description("The number of files that the walk of the folder found.")
            Field("filesParsed", at: \.filesParsed).description("The number of files that the tree-sitter layer indexed.")
            Field("filesEmbedded", at: \.filesEmbedded).description("The number of files that the embedding layer indexed.")
            Field("filesLspIndexed", at: \.filesLspIndexed)
                .description("The number of files that the language-server layer indexed.")
            Field("filesLspUnavailable", at: \.filesLspUnavailable)
                .description(
                    "The number of files that the language-server layer did not index and that no running server "
                        + "can index now.")
            Field("isEmbeddingEnabled", at: \.isEmbeddingEnabled)
                .description("Whether the embedding layer is on. When it is off, filesEmbedded does not grow.")
            Field("isDrained", at: \.isDrained).description("Whether each layer that is on caught up with the walk.")
        }
        .description("The progress of the index of the session folder.")
        Enum(CodeContextGraphRebuildLayer.self, as: "RebuildLayer") {
            Value(.treeSitter).description("The tree-sitter layer.")
            Value(.lsp).description("The language-server layer.")
            Value(.embedding).description("The embedding layer.")
            Value(.all).description("Each layer.")
        }
        .description("A layer of the index that rebuildIndex marks dirty.")
        Input(CodeContextGraphRebuildIndexInput.self, as: "RebuildIndexInput") {
            InputField("layer", at: \.layer).defaultValue(CodeContextGraphRebuildIndexInput.defaultLayer)
                .description("The layer to rebuild.")
        }
        .description("The fields of rebuildIndex.")
    }

    /// The root queries of the management part.
    ///
    /// - Returns: The fields.
    @FieldComponentBuilder<CodeContextGraphResolver, CodeContextGraphContext>
    static func queryFields() -> [RootField] {
        Field("projects", at: CodeContextGraphResolver.projects) {
            CodeContextGraphPaging.firstArgument(\CodeContextGraphPageArguments.first)
            CodeContextGraphPaging.afterArgument(\CodeContextGraphPageArguments.after)
        }
        .description(
            "Each project of the session folder, in pages: each folder with the marker file of a language, for "
                + "example Package.swift. Gives INVALID_PAGE_SIZE or INVALID_CURSOR.")
        Field("status", at: CodeContextGraphResolver.status)
            .description("The progress of the index: the files that the walk found, and the files of each layer.")
        Field("lspStatus", at: CodeContextGraphResolver.lspStatus).description(serversDescription)
    }

    /// The mutations of the management part.
    ///
    /// - Returns: The fields.
    @FieldComponentBuilder<CodeContextGraphResolver, CodeContextGraphContext>
    static func mutationFields() -> [RootField] {
        Field("startLsp", at: CodeContextGraphResolver.startLsp)
            .description(
                "Starts the language servers again after stopLsp. The workspace detects its projects "
                    + "again. Gives each server after the start.")
        Field("stopLsp", at: CodeContextGraphResolver.stopLsp)
            .description(
                "Stops each language server, so that it releases its file locks. The index continues to answer. "
                    + "Gives each server after the stop.")
        Field("rebuildIndex", at: CodeContextGraphResolver.rebuildIndex) {
            Argument("input", at: \.input).description("The layer to rebuild.")
        }
        .description(
            "Marks the files of a layer dirty and waits for the index pass that indexes them again. Gives the "
                + "progress of the index after the pass.")
    }
}
