import Foundation
import FoundationModelsExtras
import GraphQL
import Graphiti

/// The `codeContext` GraphQL endpoint: the code intelligence of the files of
/// one session folder, and the management of its index and its language
/// servers, for the clients of a host, under the endpoint conventions of
/// EXTRAS-9 (D115).
///
/// The endpoint has the session folder scope: one `CodeContext` serves one
/// folder. A host keeps one endpoint for each folder, and checks the folder
/// of each call itself. Each direct door (`execute` and `subscribe`) runs
/// `GraphQLGate.check` with the unknown-caller rule before it runs a
/// document: a mutation of a caller with no viewer, no `ToolContext` and no
/// child run gives `UNKNOWN_CALLER`, and the marks decide what an external
/// viewer can select.
///
/// - `Query.hover(path:line:column:)` gives the hover text at a position, or
///   `null` when no layer has data.
/// - `Query.definition(path:line:column:)` gives the path and the line of
///   each definition at a position.
/// - `Query.symbols(path:)` gives the symbols of a file: the name, the kind,
///   and the first and the last line, in source order.
/// - `Query.file(path:)` gives a `CodeFile` of the index: its path, its
///   language and its outline, or `null` for a path that the index does not
///   know.
/// - `Query.symbol(name:first:after:)` gives a `SymbolPage` of the symbols of
///   a name, the best match first.
/// - `Query.position(path:line:column:)` gives a `Position` of a file of the
///   index; with no column, the column of the symbol on the line.
/// - The graph does not dead-end: a `Symbol` has its `file`, its stable `id`,
///   its `qualifiedName` and its `source`, a `CodeFile` has its `symbols`,
///   and a `Location` has its `file` and the `symbol` that holds its line.
/// - A `Position` and a `Symbol` have the navigation edges `hover`,
///   `definition`, `typeDefinition`, `references`, `implementations` and
///   `callers`; a `Symbol` also has `callees`. `callers(depth:)` and
///   `callees(depth:)` give each symbol of the walk one time, at its first
///   and shallowest hop, as a `CallEdge` with its `symbol`, `depth`,
///   `location` and `file`. The root `hover` and `definition` share the code
///   of these edges.
/// - A live language server answers `CodeFile.diagnostics(severity:)` (the
///   tool operation `get diagnostics`),
///   `Position.codeActions(endLine:endColumn:only:)` (`get code_actions`)
///   and `Position.renameEdits(newName:)` (`get rename_edits`). Each one only
///   reads: `renameEdits` gives the edits
///   and writes no file. A `CodeDiagnostic` and a `FileEdit` have their
///   `file` and their `symbol`, and a `CodeAction` has its `edits`. The
///   endpoint has no root `diagnostics`.
/// - `Query.searchSymbols(query:filter:kind:maxResults:first:after:)` is the
///   standard search of the `code` group: the hits of the one search of
///   FoundationModelsMetadataRegistry (`searchPage`) over the symbols of the
///   index, in its order, that pass the filter, in the one query syntax
///   (`kind:function`), with `unknownKeys` and the count of the matches.
///   `kind` is the term `kind:<kind>` of the filter, and `maxResults` keeps
///   the best matches of the whole list.
/// - `Query.searchCode(query:topK:)` gives the ranked chunks of a code
///   search, with no score. `Query.workspaceSymbols(query:)` gives the
///   symbols that the language servers find.
///   `Query.grep(pattern:languages:glob:)` gives the line and the column of
///   each regular expression match.
///   `Query.findDuplicates(path:minSimilarity:minChunkBytes:maxPerChunk:)`
///   gives each pair of near copies.
///   `Query.queryAst(language:query:path:)` gives the matches of a
///   tree-sitter query. `Query.blastRadius(paths:symbol:scope:maxHops:)`
///   gives the files and the symbols that a change can affect.
/// - A `CodeMatch`, a `GrepMatch`, an `AstMatch` and a `BlastRadiusFile` have
///   their `file` and their `symbol`.
/// - `Query.projects(first:after:)` gives one page of the detected projects
///   (the tool operation `detect projects`), `Query.status` the progress of the index
///   (`get status`), and `Query.lspStatus` each managed language
///   server (`get lsp_status`). A `Project` has its `languageServer`, and a
///   `LanguageServer` has its `projects`.
/// - `Mutation.startLsp` (`start lsp`) and
///   `Mutation.stopLsp` (`stop lsp`) take no argument and give
///   each server after the call. `Mutation.rebuildIndex(input:)`
///   (`rebuild index`) takes a `RebuildLayer`, `ALL` by default, and gives
///   the `IndexStatus` after the index pass. Each field makes the engine
///   call of its tool operation, through the `run` of that operation.
/// - Each list in pages has the one page shape of `CodeContextGraphPaging`:
///   `{ items nextCursor total }`, with `first` (the default is 10) and
///   `after`. `total` is null for the ranked top-K lists of `searchCode` and
///   `findDuplicates`. The page of `searchSymbols` also has `unknownKeys`.
/// - `Query.cursor` and `Subscription.changes(after:)` give the changes of the
///   index (rule 9). Each id is the path of a file, relative to the folder.
///   An index pass or an LSP batch gives the files that it indexed in
///   `changed`, and a file that leaves the index is in `removed`. The index
///   does not tell a new file from a changed file, thus `added` is empty.
///
/// Each line and each column starts at 1, as at the tool boundary (see
/// ARCHITECTURE.md). A path is relative to the folder, or absolute in it. The
/// errors are the codes of `CodeContextGraphError.codes`: `INVALID_PATH`,
/// `INVALID_POSITION`, `INVALID_PATTERN`, `INVALID_AST_QUERY`,
/// `INVALID_TARGET`, the `INVALID_CURSOR` and `INVALID_PAGE_SIZE` of a page,
/// and the `INVALID_QUERY` of a filter.
public struct CodeContextGraph: GraphQLEndpoint {
    /// The name of the endpoint.
    public static let endpointName = "codeContext"

    /// The name hints of the endpoint and of its group: the real name of a
    /// wrong argument that shares no word with it, thus that the nearest
    /// search of a correction does not find. A hint only adds the real name
    /// to the correction (`extensions.correction`): the wrong name still
    /// fails validation.
    static let nameHints = [
        "Query.hover.file": "path",
        "Query.definition.file": "path",
        "Query.symbols.file": "path",
        "Query.hover.character": "column",
        "Query.definition.character": "column",
        "Query.position.file": "path",
        "Query.position.character": "column",
        "Query.file.file": "path",
        "Query.findDuplicates.file": "path",
        "Query.blastRadius.file": "paths",
    ]

    /// The name hints of the endpoint (``nameHints``, the static list), as
    /// `GraphQLEndpoint` states them, thus a door in front of the endpoint
    /// gives the same correction as the doors of the endpoint.
    public var nameHints: [String: String] {
        Self.nameHints
    }

    /// The version of the schema of the endpoint.
    static let schemaVersion = "1"

    /// The scope of the endpoint: the folder of a session.
    static let endpointScope = GraphQLEndpointScope.sessionFolder

    /// The name of the endpoint.
    public let name = endpointName

    /// The version of the schema.
    public let version = schemaVersion

    /// The scope of the endpoint: the folder of a session.
    public let scope = endpointScope

    /// The Graphiti engine of the endpoint. Each copy of the endpoint shares
    /// its resolver, so the identity of one endpoint is the symbol catalog of
    /// that resolver.
    let api: CodeContextGraphAPI

    /// The marks of the root fields: the operation of a tool that does the
    /// work of each field, with its declared facts, so that the gate of a
    /// host checks each field by its declared work
    /// (``derivedFieldMarks()``).
    public let fieldMarks: GraphQLFieldMarks

    /// The schema that the gate of each direct door checks a document
    /// against: ``executableSchema``, wrapped one time at the init.
    let gateSchema: GraphQLGateSchema

    /// Makes the endpoint over a `CodeContext`.
    ///
    /// The endpoint reads the change log of the index of the context, thus
    /// each endpoint over one context gives the same changes.
    ///
    /// - Parameter context: The code context of the session folder.
    /// - Throws: An error of the schema builder.
    public init<Connection: LanguageServerConnection>(context: CodeContext<Connection>) throws {
        try self.init(operating: context, rootDirectory: context.rootDirectory, changeLog: context.indexChanges)
    }

    /// Makes the endpoint over the operations of a code context.
    ///
    /// - Parameters:
    ///   - operating: The operations that each query calls.
    ///   - rootDirectory: The session folder: the workspace root of
    ///     `operating`.
    ///   - changeLog: The change log of the index of `operating`.
    /// - Throws: An error of the schema builder.
    init(operating: any CodeContextOperating, rootDirectory: URL, changeLog: IndexChangeLog) throws {
        api = try CodeContextGraphAPI(
            resolver: CodeContextGraphResolver(
                operating: operating, root: WorkspaceRoot(rootDirectory), changeLog: changeLog))
        gateSchema = GraphQLGateSchema(schema: api.schema.schema)
        fieldMarks = Self.derivedFieldMarks()
    }

    /// The schema of the endpoint in SDL.
    public var schema: String {
        api.sdl
    }

    /// The schema that runs the documents of the endpoint. A gate reads it,
    /// so that a check gets the arguments that the resolver gets: the SDL
    /// (``schema``) does not hold each default of a schema that is built in
    /// Swift.
    public var executableSchema: GraphQLSchema? {
        api.schema.schema
    }

    /// Runs one GraphQL document, after the gate (``gateDenial(query:variables:operationName:viewer:)``).
    ///
    /// - Parameters:
    ///   - query: The GraphQL document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    ///     The host checks the folder of the call before it reaches the
    ///     endpoint of that folder.
    /// - Returns: The GraphQL response as JSON text: the denial of the gate,
    ///   with no field run, or the response of the document.
    /// - Throws: A fault that is not a GraphQL error.
    public func execute(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> String {
        if let denial = await gateDenial(
            query: query, variables: variables, operationName: operationName, viewer: viewer)
        {
            return try denial.responseJSON()
        }
        return try await api.respond(
            to: query, variables: variables, operationName: operationName, nameHints: Self.nameHints,
            formattedWith: .sortedKeys, context: CodeContextGraphContext())
    }

    /// Starts one GraphQL subscription, after the gate
    /// (``gateDenial(query:variables:operationName:viewer:)``).
    ///
    /// `changes(after:)` gives one response for each change after the
    /// cursor. A cursor that the change log cannot resume after gives one
    /// final response with `RESYNC_REQUIRED`, and the stream then ends. A
    /// feed changes nothing, so the unknown-caller rule of the gate lets it
    /// pass; a mutation document sent to this door gets the same denial as
    /// through ``execute(query:variables:operationName:viewer:)``.
    ///
    /// - Parameters:
    ///   - query: The subscription document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    /// - Returns: The GraphQL response of each event as JSON text. A denial of
    ///   the gate gives a stream of one response with the denial, and the
    ///   stream then ends.
    /// - Throws: A fault that is not a GraphQL error.
    public func subscribe(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> AsyncThrowingStream<String, Error> {
        if let denial = await gateDenial(
            query: query, variables: variables, operationName: operationName, viewer: viewer)
        {
            let response = try denial.responseJSON()
            return AsyncThrowingStream { continuation in
                continuation.yield(response)
                continuation.finish()
            }
        }
        return try await api.subscribe(
            to: query, variables: variables, operationName: operationName, nameHints: Self.nameHints,
            formattedWith: .sortedKeys, context: CodeContextGraphContext())
    }

    /// The checks of each field that the gate of a direct door runs. The
    /// endpoint has none of its own: the deny rules and the hooks are the
    /// checks of a host, which its own gate runs before it calls the
    /// endpoint.
    private static let fieldChecks: [any GraphQLFieldCheck] = []

    /// Runs `GraphQLGate.check` on a call of a direct door, so that a host
    /// that calls this endpoint directly does not go around the gate of the
    /// composed endpoint. The gate fails closed for what it cannot resolve:
    /// a mutation of a call with no viewer, no `ToolContext.current` and no
    /// child run gives `UNKNOWN_CALLER`, and a document that the gate cannot
    /// examine gets a denial too: `GRAPHQL_PARSE_FAILED`,
    /// `GRAPHQL_VALIDATION_FAILED`, `DOCUMENT_TOO_LARGE` or
    /// `GATE_CANNOT_CHECK`. Before the engine reads a document, the gate
    /// refuses one that is past a ceiling of size or depth, or in which a
    /// name selects no one operation or fragment
    /// (`GraphQLDocumentRefusal`). A denial is final at the door, for each
    /// code: the door gives it and runs no field.
    ///
    /// The gate, not the engine, corrects a wrong name, so it gets the name
    /// hints of the endpoint (``nameHints``) for the correction.
    ///
    /// The call is a child run when its `ToolContext` has a parent session,
    /// as for the hosts of the child runs.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    /// - Returns: The first denial, or `nil` when the call can run.
    private func gateDenial(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async -> GraphQLFieldDenial? {
        await GraphQLGate.check(
            query: query, variables: variables, operationName: operationName, endpoint: self, schema: gateSchema,
            viewer: viewer, checks: Self.fieldChecks, isChildRun: ToolContext.current?.parentSessionID != nil,
            refusesUnknownCaller: true, nameHints: Self.nameHints)
    }
}

/// The Graphiti engine of the `codeContext` endpoint.
struct CodeContextGraphAPI: API {
    /// The root resolver.
    let resolver: CodeContextGraphResolver

    /// The schema.
    let schema: Graphiti.Schema<CodeContextGraphResolver, CodeContextGraphContext>

    /// The description of the `path` argument of each query.
    private static let pathDescription =
        "The path of the file, relative to the session folder, or absolute in the session folder."

    /// Gives the arguments of a `references` field: the page and
    /// `includeDeclaration`.
    ///
    /// - Returns: The arguments.
    private static func referencesArguments() -> [ArgumentComponent<CodeContextGraphReferencesArguments>] {
        [
            CodeContextGraphPaging.firstArgument(\CodeContextGraphReferencesArguments.first),
            CodeContextGraphPaging.afterArgument(\CodeContextGraphReferencesArguments.after),
            Argument(CodeContextGraphReferencesArguments.includeDeclarationArgument, at: \.includeDeclaration)
                .defaultValue(CodeContextDefaults.referencesIncludeDeclaration)
                .description("Whether the list also holds the declaration of the symbol."),
        ]
    }

    /// Gives the arguments of an `implementations` field: the page.
    ///
    /// - Returns: The arguments `first` and `after`.
    private static func implementationsArguments() -> [ArgumentComponent<CodeContextGraphImplementationsArguments>] {
        [
            CodeContextGraphPaging.firstArgument(\CodeContextGraphImplementationsArguments.first),
            CodeContextGraphPaging.afterArgument(\CodeContextGraphImplementationsArguments.after),
        ]
    }

    /// Gives the `depth` argument of a `callers` or `callees` field.
    ///
    /// - Returns: The argument.
    private static func depthArgument() -> ArgumentComponent<CodeContextGraphCallsArguments> {
        Argument("depth", at: \.depth).defaultValue(CodeContextGraphResolver.defaultCallDepth)
            .description(
                "The most hops of the walk, from 1 to \(CallGraphOps.maxDepthLimit). A value out of that range is "
                    + "read as the nearest one.")
    }

    /// Builds the schema over a resolver.
    ///
    /// - Parameter resolver: The root resolver.
    /// - Throws: An error of the schema builder.
    init(resolver: CodeContextGraphResolver) throws {
        self.resolver = resolver
        schema = try Self.makeSchema()
    }

    /// Builds the schema. The schema needs the type of the root resolver,
    /// not a resolver: a field reads its resolver at a call. Thus
    /// ``CodeContextGraph/schemaParts()`` builds the schema of each engine
    /// with no `CodeContext`.
    ///
    /// - Returns: The schema.
    /// - Throws: An error of the schema builder.
    static func makeSchema() throws -> Graphiti.Schema<CodeContextGraphResolver, CodeContextGraphContext> {
        try SchemaBuilder(CodeContextGraphResolver.self, CodeContextGraphContext.self)
            .addToolkitScalars()
            .addToolkitIDScalar()
            .add {
                Enum(CodeContextGraphSymbolKind.self, as: "SymbolKind") {
                    Value(.function).description("A free function.")
                    Value(.method).description("A function of a type.")
                    Value(.type).description("A type declaration: a class, a struct, an enum, a protocol or a trait.")
                    Value(.other).description("Each other kind, for example a module or a constant.")
                }
                .description("The kind of a symbol.")
                Type(CodeContextGraphHover.self, as: "Hover") {
                    Field("text", at: \.text)
                        .description("The hover text: Markdown, a signature, or the source of the symbol.")
                }
                .description("The hover text at a position.")
                Type(CodeContextGraphLocation.self, as: "Location") {
                    Field("path", at: \.path)
                        .description(
                            "The path of the file, relative to the session folder, or absolute when the file is "
                                + "not in the folder.")
                    Field("line", at: \.line).description("The line of the start of the place. The first line is 1.")
                    Field("file", at: CodeContextGraphLocation.file).description("The file of the location.")
                    Field("symbol", at: CodeContextGraphLocation.symbol)
                        .description("The narrowest symbol that holds the line, or null when no symbol holds it.")
                }
                .description(
                    "The file and the line of a place in the code: a definition, a reference, an implementation or "
                        + "a call.")
                Type(CodeContextGraphSymbol.self, as: "Symbol") {
                    Field("name", at: \.name).description("The short name of the symbol.")
                    Field("kind", at: \.kind).description("The kind of the symbol.")
                    Field("startLine", at: \.startLine).description("The first line of the symbol. The first line is 1.")
                    Field("endLine", at: \.endLine).description("The last line of the symbol. The first line is 1.")
                    Field("id", at: \.id)
                        .description("The stable id of the symbol: the path of its file, its qualified name and its first line.")
                    Field("qualifiedName", at: \.qualifiedName)
                        .description("The fully qualified name of the symbol, for example Greeter.greet.")
                    Field("file", at: CodeContextGraphSymbol.file).description("The file of the symbol.")
                    Field("source", at: CodeContextGraphSymbol.source)
                        .description(
                            "The source text of the symbol, empty when the index holds no text for it, as for a "
                                + "symbol that only a language server gave.")
                    Field("hover", at: CodeContextGraphSymbol.hover)
                        .description("The hover text at the name of the symbol, or null when no layer has data.")
                    Field("definition", at: CodeContextGraphSymbol.definition)
                        .description("The location of each definition of the symbol, empty when no layer has data.")
                    Field("typeDefinition", at: CodeContextGraphSymbol.typeDefinition)
                        .description(
                            "The location of each definition of the type of the symbol, empty when no layer has data.")
                    Field(CodeContextGraphReferencesArguments.fieldName, at: CodeContextGraphSymbol.references, Self.referencesArguments)
                        .description(
                            "The places that use the symbol, in pages. Gives INVALID_PAGE_SIZE or INVALID_CURSOR.")
                    Field(CodeContextGraphImplementationsArguments.fieldName, at: CodeContextGraphSymbol.implementations, Self.implementationsArguments)
                        .description(
                            "The implementations of the symbol, in pages. Gives INVALID_PAGE_SIZE or INVALID_CURSOR.")
                    Field("callers", at: CodeContextGraphSymbol.callers, Self.depthArgument)
                        .description(
                            "The symbols that call this symbol. To inspect each hop, nest the field: "
                                + "callers { symbol { callers { ... } } }. For the transitive set in one call, give depth: "
                                + "each symbol is given one time, at its first and shallowest hop, thus a cycle ends the "
                                + "walk.")
                    Field("callees", at: CodeContextGraphSymbol.callees, Self.depthArgument)
                        .description(
                            "The symbols that this symbol calls. To inspect each hop, nest the field: "
                                + "callees { symbol { callees { ... } } }. For the transitive set in one call, give depth: "
                                + "each symbol is given one time, at its first and shallowest hop, thus a cycle ends the "
                                + "walk.")
                }
                .description("One symbol of a file.")
                Type(CodeContextGraphFile.self, as: "CodeFile") {
                    Field("path", at: \.path)
                        .description(
                            "The path of the file, relative to the session folder, or absolute when the file is "
                                + "not in the folder.")
                    Field("language", at: \.language)
                        .description("The language of the file, for example swift, or null for an extension that no language reads.")
                    Field("symbols", at: CodeContextGraphFile.symbols)
                        .description("The outline of the file: each symbol, in source order.")
                    Field("diagnostics", at: CodeContextGraphFile.diagnostics) {
                        Argument("severity", at: \.severity)
                            .description(
                                "The lowest severity to report. The default is \(CodeContextGraphDiagnosticSeverity(CodeContextDefaults.diagnosticsSeverity).rawValue).")
                    }
                    .description(
                        "Each error and warning that a live language server reports on the file, empty when no "
                            + "server reports on it.")
                }
                .description("One file of the session folder.")
                CodeContextGraphPaging.filteredPageType(of: CodeContextGraphSymbol.self, named: "Symbol")
                CodeContextGraphPaging.pageType(of: CodeContextGraphLocation.self, named: "Location")
                Type(CodeContextGraphPositionNode.self, as: "Position") {
                    Field("path", at: \.path).description("The path of the file, relative to the session folder.")
                    Field("line", at: \.line).description("The line. The first line is 1.")
                    Field("column", at: \.column)
                        .description(
                            "The UTF-16 column: the column of the call, or the column of the symbol that the "
                                + "endpoint found on the line. The first column is 1.")
                    Field("symbol", at: CodeContextGraphPositionNode.symbol)
                        .description("The narrowest symbol that holds the line, or null when no symbol holds it.")
                    Field("hover", at: CodeContextGraphPositionNode.hover)
                        .description("The hover text at the position, or null when no layer has data.")
                    Field("definition", at: CodeContextGraphPositionNode.definition)
                        .description(
                            "The location of each definition of the symbol at the position, empty when no layer has "
                                + "data.")
                    Field("typeDefinition", at: CodeContextGraphPositionNode.typeDefinition)
                        .description(
                            "The location of each definition of the type of the symbol at the position, empty when no "
                                + "layer has data.")
                    Field(CodeContextGraphReferencesArguments.fieldName, at: CodeContextGraphPositionNode.references, Self.referencesArguments)
                        .description(
                            "The places that use the symbol at the position, in pages. Gives INVALID_PAGE_SIZE or "
                                + "INVALID_CURSOR.")
                    Field(CodeContextGraphImplementationsArguments.fieldName, at: CodeContextGraphPositionNode.implementations, Self.implementationsArguments)
                        .description(
                            "The implementations of the symbol at the position, in pages. Gives INVALID_PAGE_SIZE or "
                                + "INVALID_CURSOR.")
                    Field("callers", at: CodeContextGraphPositionNode.callers)
                        .description(
                            "The symbols that call the symbol at the position, at the first hop. Nest "
                                + "symbol { callers } to inspect the next hop.")
                    Field("codeActions", at: CodeContextGraphPositionNode.codeActions) {
                        Argument("endLine", at: \.endLine)
                            .description("The line of the end of the range. The first line is 1. Omit it for the line of the position.")
                        Argument("endColumn", at: \.endColumn)
                            .description(
                                "The UTF-16 column of the end of the range. The first column is 1. Omit it for the "
                                    + "column of the position.")
                        Argument("only", at: \.only)
                            .description(
                                "The kinds of code action to keep, for example quickfix or refactor. Omit it for "
                                    + "each kind.")
                    }
                    .description(
                        "The code actions of the range from the position to the end, for example a quick fix or a "
                            + "refactor, empty when no live language server answers. Gives INVALID_POSITION.")
                    Field("renameEdits", at: CodeContextGraphPositionNode.renameEdits) {
                        Argument("newName", at: \.newName).description("The new name of the symbol at the position.")
                    }
                    .description(
                        "The edits of a rename of the symbol at the position, empty when the symbol cannot be "
                            + "renamed. It writes no file: apply the edits to rename.")
                }
                .description("One position of a file, with the navigation edges at it.")
                Type(CodeContextGraphCallEdge.self, as: "CallEdge") {
                    Field("symbol", at: \.symbol).description("The symbol that the walk reached: a caller, or a callee.")
                    Field("depth", at: \.depth).description("The hop at which the walk reached the symbol. The first hop is 1.")
                    Field("location", at: \.location).description("The call that makes the edge, in the file of the caller.")
                    Field("file", at: CodeContextGraphCallEdge.file).description("The file that holds the call.")
                }
                .description("One symbol of a walk of calls, the hop at which the walk reached it, and the call.")
                Type(IDChange.self, as: "CodeContextChange") {
                    Field("cursor", at: \.cursor).description("The cursor that resumes after this change.")
                    Field("at", at: \.at).description("The time of the change of the index.")
                    Field("added", at: \.added)
                        .description(
                            "Always empty: the index does not tell a new file from a changed file. A new file is "
                                + "in changed.")
                    Field("changed", at: \.changed)
                        .description("The paths of the files that the index indexed again, relative to the folder.")
                    Field("removed", at: \.removed)
                        .description("The paths of the files that left the index, relative to the folder.")
                }
                .description("One change of the index of the session folder.")
            }
            .addQuery {
                Field("cursor", at: CodeContextGraphResolver.cursor)
                    .description("The cursor of the newest change of the index, for changes(after:).")
                Field("hover", at: CodeContextGraphResolver.hover) {
                    Argument("path", at: \.path).description(Self.pathDescription)
                    Argument("line", at: \.line).description("The line. The first line is 1.")
                    Argument("column", at: \.column).description("The UTF-16 column. The first column is 1.")
                }
                .description(
                    "The hover text at a position, or null when no layer has data. "
                        + "Gives INVALID_PATH or INVALID_POSITION.")
                Field("definition", at: CodeContextGraphResolver.definition) {
                    Argument("path", at: \.path).description(Self.pathDescription)
                    Argument("line", at: \.line).description("The line. The first line is 1.")
                    Argument("column", at: \.column).description("The UTF-16 column. The first column is 1.")
                }
                .description(
                    "The location of each definition of the symbol at a position, empty when no layer has data. "
                        + "Gives INVALID_PATH or INVALID_POSITION.")
                Field("symbols", at: CodeContextGraphResolver.symbols) {
                    Argument("path", at: \.path).description(Self.pathDescription)
                }
                .description("Each symbol of a file, in source order. Gives INVALID_PATH.")
                Field("file", at: CodeContextGraphResolver.file) {
                    Argument("path", at: \.path).description(Self.pathDescription)
                }
                .description("A file of the index, or null when the index does not know the path. Gives INVALID_PATH.")
                Field(CodeContextGraphSymbolArguments.fieldName, at: CodeContextGraphResolver.symbol) {
                    Argument(CodeContextGraphSymbolArguments.nameArgument, at: \.name).description("The name or the qualified name of the symbol, for example Greeter.greet.")
                    CodeContextGraphPaging.firstArgument(\CodeContextGraphSymbolArguments.first)
                    CodeContextGraphPaging.afterArgument(\CodeContextGraphSymbolArguments.after)
                }
                .description(
                    "The symbols of a name, the best match first. Gives INVALID_PAGE_SIZE or INVALID_CURSOR.")
                Field("position", at: CodeContextGraphResolver.position) {
                    Argument("path", at: \.path).description(Self.pathDescription)
                    Argument("line", at: \.line).description("The line. The first line is 1.")
                    Argument("column", at: \.column)
                        .description(
                            "The UTF-16 column. The first column is 1. Leave it out to use the symbol on the line.")
                }
                .description(
                    "A position of a file of the index, or null when the index does not know the path. "
                        + "Gives INVALID_PATH or INVALID_POSITION.")
            }
            .add(CodeContextGraphEditSchema.types)
            .add(CodeContextGraphSearchSchema.types)
            .addQuery(CodeContextGraphSearchSchema.queryFields)
            .add(CodeContextGraphManagementSchema.types)
            .addQuery(CodeContextGraphManagementSchema.queryFields)
            .addMutation(CodeContextGraphManagementSchema.mutationFields)
            .addSubscription {
                SubscriptionField(
                    "changes",
                    at: { (entry: KeyedChangeLogEntry<ChangedIDs, String>) in
                        { (_: CodeContextGraphContext, _: CodeContextGraphChangesArguments) async throws -> IDChange in
                            IDChange(cursor: entry.cursor, at: entry.at, ids: entry.event)
                        }
                    },
                    atSub: CodeContextGraphResolver.changes
                ) {
                    Argument("after", at: \.after)
                        .description("The cursor to resume after, from cursor or a change. Omit it for the new changes only.")
                }
                .description(
                    "One change for each index pass or LSP batch that indexes files, and for each file that leaves "
                        + "the index. A reader that is behind gets the newest change of each file. A cursor that "
                        + "cannot resume gives RESYNC_REQUIRED.")
            }
            .build()
    }
}
