import Foundation
import FoundationModelsExtras
import GraphQL
import Graphiti

// The GraphQL schema of the `codeContext` endpoint: the `SymbolKind` enum,
// the `Hover`, `Location`, `Symbol`, `CodeFile`, `Position` and `CallEdge`
// object types, the arguments, and the root resolver over one `CodeContext`
// and the change log of its index.

// MARK: - Enums

/// The kind of a symbol, as the `codeContext` endpoint names it.
enum CodeContextGraphSymbolKind: String, Codable, CaseIterable, Sendable {
    /// A free function.
    case function = "FUNCTION"

    /// A function of a type.
    case method = "METHOD"

    /// A type declaration: a class, a struct, an enum, a protocol or a trait.
    case type = "TYPE"

    /// Each other kind, for example a module or a constant.
    case other = "OTHER"

    /// Gives the GraphQL name of the kind of a symbol of the index.
    ///
    /// - Parameter kind: The kind of the symbol in the index.
    init(_ kind: SymbolMetaType) {
        switch kind {
        case .function:
            self = .function
        case .method:
            self = .method
        case .type:
            self = .type
        case .other:
            self = .other
        }
    }
}

// MARK: - Object types

/// The `Hover` object: the hover text at a position.
struct CodeContextGraphHover: Codable, Sendable {
    /// The hover text: Markdown, a signature, or the source of the symbol.
    let text: String
}

/// The `Location` object: the file and the line of a place in the code (a
/// definition, a reference, an implementation or a call), with the edges to
/// the file and to the symbol that holds the line.
struct CodeContextGraphLocation: CodeContextGraphPlace {
    /// The path of the file, relative to the session folder, or absolute when
    /// the file is not in the folder.
    let path: String

    /// The 1-based line of the start of the place.
    let line: Int

    /// The 1-based UTF-16 column of the start of the place. The schema does
    /// not give it: it tells two places of one line apart in a page.
    let column: Int

    /// The resolver of the edges of the location.
    let resolver: CodeContextGraphResolver

    /// The id of the location in a page: its path, its line and its column.
    var pageID: String {
        "\(path):\(line):\(column)"
    }

    /// The 1-based line that the `symbol` edge looks up.
    var anchorLine: Int {
        line
    }

    /// Makes the object of one place in the code.
    ///
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - line: The 0-based line of the engine.
    ///   - column: The 0-based UTF-16 column of the engine.
    ///   - resolver: The resolver of the edges of the location.
    init(path: String, line: Int, column: Int, resolver: CodeContextGraphResolver) {
        self.path = path
        self.line = ToolCoordinates.oneBased(line: line)
        self.column = ToolCoordinates.oneBased(column: column)
        self.resolver = resolver
    }

    /// Makes the object of the start of a range of the engine.
    ///
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - range: The 0-based range of the engine.
    ///   - resolver: The resolver of the edges of the location.
    init(path: String, range: LSPRange, resolver: CodeContextGraphResolver) {
        self.init(path: path, line: range.start.line, column: range.start.character, resolver: resolver)
    }

}

/// A symbol of the index that a `Symbol` object is made from: the fields that
/// `SymbolLocation` and `SymbolMatch` share, with 0-based lines.
protocol CodeContextGraphIndexedSymbol {
    /// The short name of the symbol.
    var name: String { get }

    /// The fully qualified path of the symbol.
    var qualifiedPath: String { get }

    /// The kind of the symbol in the index.
    var kind: SymbolMetaType { get }

    /// The file of the symbol, relative to the workspace root.
    var filePath: String { get }

    /// The 0-based first line of the symbol.
    var startLine: Int { get }

    /// The 0-based last line of the symbol.
    var endLine: Int { get }

    /// The 0-based UTF-16 column of the start of the symbol.
    var startColumn: Int { get }
}

extension SymbolLocation: CodeContextGraphIndexedSymbol {}

extension SymbolMatch: CodeContextGraphIndexedSymbol {}

/// The `Symbol` object: one symbol of a file, with the edges to its file, its
/// source, and the navigation edges at its name.
struct CodeContextGraphSymbol: CodeContextGraphFileEdge {
    /// The stable id: the path, the qualified name and the 1-based first
    /// line, as `<path>#<qualifiedName>@<startLine>`.
    let id: ToolkitID

    /// The short name of the symbol.
    let name: String

    /// The fully qualified name of the symbol, for example `Greeter.greet`.
    let qualifiedName: String

    /// The kind of the symbol.
    let kind: CodeContextGraphSymbolKind

    /// The path of the file of the symbol, relative to the session folder.
    let path: String

    /// The 1-based first line of the symbol.
    let startLine: Int

    /// The 1-based last line of the symbol.
    let endLine: Int

    /// The 0-based UTF-16 column of the start of the symbol, for the walk of
    /// its call graph. The schema does not give it.
    let startColumn: Int

    /// The resolver of the edges of the symbol.
    let resolver: CodeContextGraphResolver

    /// Makes the object of one symbol of the index: a symbol of an outline,
    /// or a symbol that a lookup by name matched.
    ///
    /// - Parameters:
    ///   - symbol: The symbol, with 0-based lines.
    ///   - resolver: The resolver of the edges of the symbol.
    init(_ symbol: some CodeContextGraphIndexedSymbol, resolver: CodeContextGraphResolver) {
        name = symbol.name
        qualifiedName = symbol.qualifiedPath
        kind = CodeContextGraphSymbolKind(symbol.kind)
        path = symbol.filePath
        startLine = ToolCoordinates.oneBased(line: symbol.startLine)
        endLine = ToolCoordinates.oneBased(line: symbol.endLine)
        startColumn = symbol.startColumn
        id = Self.stableID(of: symbol)
        self.resolver = resolver
    }

    /// Makes the stable id of a symbol of the index, as ``id`` has it.
    ///
    /// - Parameter symbol: The symbol, with 0-based lines.
    /// - Returns: `<path>#<qualifiedName>@<startLine>`, with the 1-based
    ///   first line.
    static func stableID(of symbol: some CodeContextGraphIndexedSymbol) -> ToolkitID {
        ToolkitID("\(symbol.filePath)#\(symbol.qualifiedPath)@\(ToolCoordinates.oneBased(line: symbol.startLine))")
    }

    /// Resolves `Symbol.source`.
    ///
    /// - Returns: The source text of the symbol, empty when the index holds
    ///   no text for it.
    /// - Throws: The error of the operation.
    func source(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> String {
        try await resolver.source(of: self)
    }

    /// Resolves `Symbol.hover`.
    ///
    /// - Returns: The hover text at the name of the symbol, or `nil` when no
    ///   layer has data.
    /// - Throws: The error of the operation.
    func hover(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> CodeContextGraphHover? {
        try await resolver.hoverText(at: resolver.enginePosition(of: self))
    }

    /// Resolves `Symbol.definition`.
    ///
    /// - Returns: The location of each definition of the symbol.
    /// - Throws: The error of the operation.
    func definition(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> [CodeContextGraphLocation] {
        try await resolver.definitionLocations(at: resolver.enginePosition(of: self))
    }

    /// Resolves `Symbol.typeDefinition`.
    ///
    /// - Returns: The location of each definition of the type of the symbol.
    /// - Throws: The error of the operation.
    func typeDefinition(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> [CodeContextGraphLocation] {
        try await resolver.typeDefinitionLocations(at: resolver.enginePosition(of: self))
    }

    /// Resolves `Symbol.references`.
    ///
    /// - Parameter arguments: The page and whether the declaration counts.
    /// - Returns: One page of the places that use the symbol.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func references(
        context _: CodeContextGraphContext, arguments: CodeContextGraphReferencesArguments
    ) async throws -> Page<CodeContextGraphLocation> {
        try await resolver.referencePage(at: resolver.enginePosition(of: self), arguments: arguments)
    }

    /// Resolves `Symbol.implementations`.
    ///
    /// - Parameter arguments: The page.
    /// - Returns: One page of the implementations of the symbol.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func implementations(
        context _: CodeContextGraphContext, arguments: CodeContextGraphImplementationsArguments
    ) async throws -> Page<CodeContextGraphLocation> {
        try await resolver.implementationPage(at: resolver.enginePosition(of: self), arguments: arguments)
    }

    /// Resolves `Symbol.callers`.
    ///
    /// - Parameter arguments: The depth of the walk.
    /// - Returns: Each symbol that calls the symbol, at most `depth` hops
    ///   away, one time at its shallowest hop.
    /// - Throws: The error of the operation.
    func callers(
        context _: CodeContextGraphContext, arguments: CodeContextGraphCallsArguments
    ) async throws -> [CodeContextGraphCallEdge] {
        try await resolver.callEdges(of: self, walking: .callers, depth: arguments.depth)
    }

    /// Resolves `Symbol.callees`.
    ///
    /// - Parameter arguments: The depth of the walk.
    /// - Returns: Each symbol that the symbol calls, at most `depth` hops
    ///   away, one time at its shallowest hop.
    /// - Throws: The error of the operation.
    func callees(
        context _: CodeContextGraphContext, arguments: CodeContextGraphCallsArguments
    ) async throws -> [CodeContextGraphCallEdge] {
        try await resolver.callEdges(of: self, walking: .callees, depth: arguments.depth)
    }
}

/// The `CodeFile` object: one file of the session folder, with its outline.
struct CodeContextGraphFile: Sendable {
    /// The path of the file, relative to the session folder, or absolute when
    /// the file is not in the folder.
    let path: String

    /// The name of the language of the file, for example `swift`, or `nil`
    /// when no language module reads its extension.
    let language: String?

    /// The resolver of the outline of the file.
    let resolver: CodeContextGraphResolver

    /// Makes the object of one file.
    ///
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - resolver: The resolver of the outline of the file.
    init(path: String, resolver: CodeContextGraphResolver) {
        self.path = path
        language = Languages.module(forFileExtension: Languages.normalizedFileExtension(ofPath: path))?.name
        self.resolver = resolver
    }

    /// Resolves `CodeFile.symbols`.
    ///
    /// - Returns: Each symbol of the file, in source order.
    /// - Throws: The error of the operation.
    func symbols(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> [CodeContextGraphSymbol] {
        try await resolver.outline(of: path)
    }

    /// Resolves `CodeFile.diagnostics`.
    ///
    /// - Parameter arguments: The lowest severity to report.
    /// - Returns: Each diagnostic of the file, empty when no live language
    ///   server reports on it.
    /// - Throws: The error of the operation.
    func diagnostics(
        context _: CodeContextGraphContext, arguments: CodeContextGraphDiagnosticsArguments
    ) async throws -> [CodeContextGraphDiagnostic] {
        try await resolver.diagnostics(
            ofFile: path, severity: arguments.severity?.engineSeverity ?? CodeContextDefaults.diagnosticsSeverity)
    }
}

/// The `Position` object: one position of a file, with the navigation edges
/// at it.
struct CodeContextGraphPositionNode: Sendable {
    /// The path of the file, relative to the session folder.
    let path: String

    /// The 1-based line.
    let line: Int

    /// The 1-based UTF-16 column: the column of the call, or the column that
    /// the endpoint found on the line.
    let column: Int

    /// The position in the coordinates of the engine.
    let position: CodeContextGraphPosition

    /// The resolver of the edges of the position.
    let resolver: CodeContextGraphResolver

    /// Makes the object of one position.
    ///
    /// - Parameters:
    ///   - position: The position in the coordinates of the engine.
    ///   - resolver: The resolver of the edges of the position.
    init(_ position: CodeContextGraphPosition, resolver: CodeContextGraphResolver) {
        path = position.path
        line = ToolCoordinates.oneBased(line: position.line)
        column = ToolCoordinates.oneBased(column: position.character)
        self.position = position
        self.resolver = resolver
    }

    /// Resolves `Position.symbol`.
    ///
    /// - Returns: The narrowest symbol that holds the line, or `nil` when no
    ///   symbol of the index holds it.
    /// - Throws: The error of the operation.
    func symbol(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> CodeContextGraphSymbol? {
        try await resolver.narrowestSymbol(inFile: position.path, holding: position.line)
    }

    /// Resolves `Position.hover`.
    ///
    /// - Returns: The hover text, or `nil` when no layer has data.
    /// - Throws: The error of the operation.
    func hover(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> CodeContextGraphHover? {
        try await resolver.hoverText(at: position)
    }

    /// Resolves `Position.definition`.
    ///
    /// - Returns: The location of each definition of the symbol at the
    ///   position.
    /// - Throws: The error of the operation.
    func definition(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> [CodeContextGraphLocation] {
        try await resolver.definitionLocations(at: position)
    }

    /// Resolves `Position.typeDefinition`.
    ///
    /// - Returns: The location of each definition of the type of the symbol
    ///   at the position.
    /// - Throws: The error of the operation.
    func typeDefinition(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> [CodeContextGraphLocation] {
        try await resolver.typeDefinitionLocations(at: position)
    }

    /// Resolves `Position.references`.
    ///
    /// - Parameter arguments: The page and whether the declaration counts.
    /// - Returns: One page of the places that use the symbol at the position.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func references(
        context _: CodeContextGraphContext, arguments: CodeContextGraphReferencesArguments
    ) async throws -> Page<CodeContextGraphLocation> {
        try await resolver.referencePage(at: position, arguments: arguments)
    }

    /// Resolves `Position.implementations`.
    ///
    /// - Parameter arguments: The page.
    /// - Returns: One page of the implementations of the symbol at the
    ///   position.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func implementations(
        context _: CodeContextGraphContext, arguments: CodeContextGraphImplementationsArguments
    ) async throws -> Page<CodeContextGraphLocation> {
        try await resolver.implementationPage(at: position, arguments: arguments)
    }

    /// Resolves `Position.callers`.
    ///
    /// - Returns: Each symbol that calls the symbol at the position.
    /// - Throws: The error of the operation.
    func callers(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> [CodeContextGraphCallEdge] {
        try await resolver.inboundCallEdges(at: position)
    }

    /// Resolves `Position.codeActions`.
    ///
    /// - Parameter arguments: The 1-based end of the range from the position.
    /// - Returns: Each code action of the range.
    /// - Throws: `CodeContextGraphError.invalidPosition` for an end less than
    ///   1, and the error of the operation.
    func codeActions(
        context _: CodeContextGraphContext, arguments: CodeContextGraphCodeActionsArguments
    ) async throws -> [CodeContextGraphCodeAction] {
        try await resolver.codeActions(from: self, arguments: arguments)
    }

    /// Resolves `Position.renameEdits`. It writes no file.
    ///
    /// - Parameter arguments: The new name.
    /// - Returns: Each edit of the rename of the symbol at the position.
    /// - Throws: The error of the operation.
    func renameEdits(
        context _: CodeContextGraphContext, arguments: CodeContextGraphRenameEditsArguments
    ) async throws -> [CodeContextGraphFileEdit] {
        try await resolver.renameEdits(at: position, newName: arguments.newName)
    }
}

/// The `CallEdge` object: one symbol of a walk of calls, the hop at which the
/// walk reached it, and the call.
struct CodeContextGraphCallEdge: CodeContextGraphFileEdge {
    /// The symbol that the walk reached: a caller, or a callee.
    let symbol: CodeContextGraphSymbol

    /// The hop at which the walk reached the symbol. The first hop is 1.
    let depth: Int

    /// The call that makes the edge, in the file of the caller.
    let location: CodeContextGraphLocation

    /// The path of the file that holds the call, for the `file` edge.
    var path: String {
        location.path
    }

    /// The resolver of the edges.
    var resolver: CodeContextGraphResolver {
        location.resolver
    }
}

// MARK: - Arguments

/// The arguments of `Query.hover` and `Query.definition`.
struct CodeContextGraphPositionArguments: Codable, Sendable {
    /// The path of the file, relative to the session folder or absolute in it.
    let path: String

    /// The 1-based line.
    let line: Int

    /// The 1-based UTF-16 column.
    let column: Int
}

/// The arguments of `Query.position`.
struct CodeContextGraphPositionNodeArguments: Codable, Sendable {
    /// The path of the file, relative to the session folder or absolute in it.
    let path: String

    /// The 1-based line.
    let line: Int

    /// The 1-based UTF-16 column, or `nil` to find the column of the symbol
    /// on the line.
    let column: Int?
}

/// The arguments of `implementations` of `Position` and `Symbol`.
struct CodeContextGraphImplementationsArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "implementations"

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The identity of the list of these arguments at a position, for its
    /// cursors: the field and the position, the one value that changes the
    /// set of the implementations.
    ///
    /// - Parameter position: The position that the list hangs on.
    /// - Returns: The identity of the list.
    func list(at position: CodeContextGraphPosition) -> PageList {
        position.pageList(field: Self.fieldName)
    }
}

/// The arguments of `references` of `Position` and `Symbol`.
struct CodeContextGraphReferencesArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "references"

    /// The name of the argument `includeDeclaration`, and of its part in the
    /// identity of the list.
    static let includeDeclarationArgument = "includeDeclaration"

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// Whether the list also holds the declaration, or `nil` for the default.
    let includeDeclaration: Bool?

    /// Whether the list holds the declaration: the argument, or the default.
    var holdsDeclaration: Bool {
        includeDeclaration ?? CodeContextDefaults.referencesIncludeDeclaration
    }

    /// The identity of the list of these arguments at a position, for its
    /// cursors: the field, the position and whether the list holds the
    /// declaration, the values that change the set of the references. A
    /// cursor of one position or of one `includeDeclaration` thus gives
    /// `INVALID_CURSOR` in another.
    ///
    /// - Parameter position: The position that the list hangs on.
    /// - Returns: The identity of the list.
    func list(at position: CodeContextGraphPosition) -> PageList {
        position.pageList(field: Self.fieldName, parts: ["\(Self.includeDeclarationArgument)=\(holdsDeclaration)"])
    }
}

/// The arguments of `callers` and `callees` of `Symbol`.
struct CodeContextGraphCallsArguments: Codable, Sendable {
    /// The most hops of the walk, or `nil` for one hop.
    let depth: Int?
}

/// The arguments of `Query.symbols`.
struct CodeContextGraphFileArguments: Codable, Sendable {
    /// The path of the file, relative to the session folder or absolute in it.
    let path: String
}

/// The arguments of `Query.symbol`.
struct CodeContextGraphSymbolArguments: Codable, Sendable {
    /// The name of the field, and of its list in the identity of each cursor.
    static let fieldName = "symbol"

    /// The name of the argument `name`, and of its part in the identity of
    /// the list.
    static let nameArgument = "name"

    /// The name or the qualified name of the symbol.
    let name: String

    /// The most items of the page, or `nil` for the default size.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The identity of the list of these arguments, for its cursors: the
    /// field and the name, the one argument that changes the set and the
    /// order of the symbols. A cursor of `symbol(name: "a")` thus gives
    /// `INVALID_CURSOR` in `symbol(name: "b")`.
    var list: PageList {
        PageList(Self.fieldName, parts: ["\(Self.nameArgument)=\(name)"])
    }
}

/// The arguments of `Subscription.changes`.
struct CodeContextGraphChangesArguments: Codable, Sendable {
    /// The cursor to resume after, or `nil` for the new changes only.
    let after: String?
}

// MARK: - Resolver and context

/// The context of one call of the `codeContext` endpoint.
struct CodeContextGraphContext: GraphQLRunContext {
    /// The warnings of the call.
    let warnings = ResponseWarnings()
}

/// A position of a call, in the coordinates of the engine.
struct CodeContextGraphPosition: Equatable, Sendable {
    /// The path of the file, relative to the workspace root.
    let path: String

    /// The 0-based line.
    let line: Int

    /// The 0-based UTF-16 column.
    let character: Int

    /// Gives the identity of a list that hangs on the position, for its
    /// cursors: the field, the position as `position=<path>:<line>:<character>`
    /// and then the other parts. A list of one position is thus another list
    /// than the same field at another position.
    ///
    /// - Parameters:
    ///   - field: The name of the field of the list.
    ///   - parts: The parts of the other values that change the set of the
    ///     list, after the position.
    /// - Returns: The identity of the list.
    func pageList(field: String, parts: [String] = []) -> PageList {
        PageList(field, parts: ["position=\(path):\(line):\(character)"] + parts)
    }
}

/// The root resolver of the `codeContext` endpoint over one `CodeContext`
/// and the change log of its index.
struct CodeContextGraphResolver: Sendable {
    /// The `CodeContext` that each query calls.
    let operating: any CodeContextOperating

    /// The session folder: the workspace root of ``operating``.
    let root: WorkspaceRoot

    /// The change log of the index of ``operating``.
    let changeLog: IndexChangeLog

    /// The one catalog of the symbols of the index, for the standard search
    /// `searchSymbols`. Each copy of the resolver shares it.
    let symbolCatalog = CodeContextGraphSymbolCatalog()

    /// Resolves `Query.cursor`.
    ///
    /// - Returns: The cursor of the newest change of the index.
    /// - Throws: The error of the cursor of the change log.
    func cursor(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> String {
        try await changeLog.cursor(for: .trusted)
    }

    /// Resolves the source stream of `Subscription.changes`.
    ///
    /// - Parameter arguments: The cursor to resume after.
    /// - Returns: The changes after the cursor, or only the new changes when
    ///   there is no cursor. The stream ends with `RESYNC_REQUIRED` when the
    ///   log cannot resume after the cursor.
    func changes(
        context _: CodeContextGraphContext, arguments: CodeContextGraphChangesArguments
    ) async -> IndexChangeLog.Changes {
        await changeLog.changes(after: arguments.after, for: .trusted)
    }

    /// Resolves `Query.hover`.
    ///
    /// - Parameter arguments: The file and the 1-based position.
    /// - Returns: The hover text, or `nil` when no layer has data.
    /// - Throws: `CodeContextGraphError` for a path or a position that is not
    ///   valid, and the error of the operation.
    func hover(
        context _: CodeContextGraphContext, arguments: CodeContextGraphPositionArguments
    ) async throws -> CodeContextGraphHover? {
        try await hoverText(at: enginePosition(of: arguments))
    }

    /// Resolves `Query.definition`.
    ///
    /// - Parameter arguments: The file and the 1-based position.
    /// - Returns: The location of each definition, empty when no layer has
    ///   data.
    /// - Throws: `CodeContextGraphError` for a path or a position that is not
    ///   valid, and the error of the operation.
    func definition(
        context _: CodeContextGraphContext, arguments: CodeContextGraphPositionArguments
    ) async throws -> [CodeContextGraphLocation] {
        try await definitionLocations(at: enginePosition(of: arguments))
    }

    /// Resolves `Query.symbols`.
    ///
    /// - Parameter arguments: The file.
    /// - Returns: Each symbol of the file, in source order.
    /// - Throws: `CodeContextGraphError.invalidPath` for a path that is not
    ///   valid, and the error of the operation.
    func symbols(
        context _: CodeContextGraphContext, arguments: CodeContextGraphFileArguments
    ) async throws -> [CodeContextGraphSymbol] {
        try await outline(of: relativePath(of: arguments.path))
    }

    /// Converts the file and the 1-based position of a call to the
    /// coordinates of the engine.
    ///
    /// - Parameter arguments: The arguments of the call.
    /// - Returns: The relative path, the 0-based line and the 0-based column.
    /// - Throws: `CodeContextGraphError.invalidPosition` for a line or a
    ///   column less than 1, and `CodeContextGraphError.invalidPath` for a
    ///   path that is not valid.
    func enginePosition(of arguments: CodeContextGraphPositionArguments) throws -> CodeContextGraphPosition {
        try Self.checkPosition(line: arguments.line, column: arguments.column)
        return CodeContextGraphPosition(
            path: try relativePath(of: arguments.path),
            line: ToolCoordinates.zeroBased(line: arguments.line),
            character: ToolCoordinates.zeroBased(column: arguments.column))
    }

    /// Checks the 1-based line and column of a call.
    ///
    /// - Parameters:
    ///   - line: The 1-based line that the call sent.
    ///   - column: The 1-based column that the call sent, or `nil` when the
    ///     call left it out.
    /// - Throws: `CodeContextGraphError.invalidPosition` for a line or a
    ///   column less than 1.
    static func checkPosition(line: Int, column: Int?) throws {
        guard line >= 1, column.map({ column in column >= 1 }) ?? true else {
            throw CodeContextGraphError.invalidPosition(line: line, column: column)
        }
    }

    /// Gives the path of a call relative to the session folder.
    ///
    /// - Parameter path: The path that the call sent: relative to the session
    ///   folder, or absolute in it.
    /// - Returns: The path relative to the session folder.
    /// - Throws: `CodeContextGraphError.invalidPath` for an empty path, an
    ///   absolute path that is not in the folder, and a relative path that can
    ///   leave the folder.
    func relativePath(of path: String) throws -> String {
        try root.sessionPath(of: path)
    }
}

extension WorkspaceRoot {
    /// Gives the path of a call relative to the session folder. The
    /// endpoint and each tool operation that takes a path read it here, so
    /// that one path means one file on each surface.
    ///
    /// - Parameter path: The path that the call sent: relative to the session
    ///   folder, or absolute in it.
    /// - Returns: The path relative to the session folder.
    /// - Throws: `CodeContextGraphError.invalidPath` for an empty path, an
    ///   absolute path that is not in the folder, and a relative path that can
    ///   leave the folder.
    func sessionPath(of path: String) throws(CodeContextGraphError) -> String {
        let relative = path.hasPrefix("/") ? relativePath(of: URL(fileURLWithPath: path)) : path
        guard let relative, !relative.isEmpty, RelativePath.isSafeRelativePath(relative) else {
            throw CodeContextGraphError.invalidPath(path)
        }
        return relative
    }
}
