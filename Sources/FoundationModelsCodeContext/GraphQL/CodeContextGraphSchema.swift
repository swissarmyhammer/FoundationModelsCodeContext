import Foundation
import FoundationModelsExtras
import GraphQL
import Graphiti

// The GraphQL schema of the `codeContext` endpoint: the `SymbolKind` enum,
// the `Hover`, `Location`, `Symbol` and `File` object types, the arguments,
// and the root resolver over one `CodeContext` and the change log of its
// index.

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

/// The `Location` object: the file and the line of a definition, with the
/// edges to the file and to the symbol that holds the line.
struct CodeContextGraphLocation: Sendable {
    /// The path of the file, relative to the session folder, or absolute when
    /// the file is not in the folder.
    let path: String

    /// The 1-based line of the start of the definition.
    let line: Int

    /// The resolver of the edges of the location.
    let resolver: CodeContextGraphResolver

    /// Resolves `Location.file`.
    ///
    /// - Returns: The file of the location.
    func file(context _: CodeContextGraphContext, arguments _: NoArguments) -> CodeContextGraphFile {
        CodeContextGraphFile(path: path, resolver: resolver)
    }

    /// Resolves `Location.symbol`.
    ///
    /// - Returns: The narrowest symbol of the file that holds the line, or
    ///   `nil` when no symbol of the index holds it.
    /// - Throws: The error of the operation.
    func symbol(
        context _: CodeContextGraphContext, arguments _: NoArguments
    ) async throws -> CodeContextGraphSymbol? {
        try await resolver.narrowestSymbol(inFile: path, holding: ToolCoordinates.zeroBased(line: line))
    }
}

/// The `Symbol` object: one symbol of a file, with the edges to its file and
/// its source.
struct CodeContextGraphSymbol: Sendable {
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

    /// The resolver of the edges of the symbol.
    let resolver: CodeContextGraphResolver

    /// Makes the object of one symbol of the index.
    ///
    /// - Parameters:
    ///   - symbol: The symbol, with 0-based lines.
    ///   - resolver: The resolver of the edges of the symbol.
    init(_ symbol: SymbolLocation, resolver: CodeContextGraphResolver) {
        self.init(
            name: symbol.name, qualifiedName: symbol.qualifiedPath, kind: symbol.kind, path: symbol.filePath,
            startLine: symbol.startLine, endLine: symbol.endLine,
            resolver: resolver)
    }

    /// Makes the object of one symbol that a lookup by name matched.
    ///
    /// - Parameters:
    ///   - match: The match, with 0-based lines.
    ///   - resolver: The resolver of the edges of the symbol.
    init(_ match: SymbolMatch, resolver: CodeContextGraphResolver) {
        self.init(
            name: match.name, qualifiedName: match.qualifiedPath, kind: match.kind, path: match.filePath,
            startLine: match.startLine, endLine: match.endLine,
            resolver: resolver)
    }

    /// Makes the object of one symbol.
    ///
    /// - Parameters:
    ///   - name: The short name.
    ///   - qualifiedName: The fully qualified name.
    ///   - kind: The kind in the index.
    ///   - path: The path of the file, relative to the session folder.
    ///   - startLine: The 0-based first line.
    ///   - endLine: The 0-based last line.
    ///   - resolver: The resolver of the edges of the symbol.
    private init(
        name: String, qualifiedName: String, kind: SymbolMetaType, path: String, startLine: Int, endLine: Int,
        resolver: CodeContextGraphResolver
    ) {
        self.name = name
        self.qualifiedName = qualifiedName
        self.kind = CodeContextGraphSymbolKind(kind)
        self.path = path
        self.startLine = ToolCoordinates.oneBased(line: startLine)
        self.endLine = ToolCoordinates.oneBased(line: endLine)
        id = ToolkitID("\(path)#\(qualifiedName)@\(self.startLine)")
        self.resolver = resolver
    }

    /// Resolves `Symbol.file`.
    ///
    /// - Returns: The file of the symbol.
    func file(context _: CodeContextGraphContext, arguments _: NoArguments) -> CodeContextGraphFile {
        CodeContextGraphFile(path: path, resolver: resolver)
    }

    /// Resolves `Symbol.source`.
    ///
    /// - Returns: The source text of the symbol, empty when the index holds
    ///   no text for it.
    /// - Throws: The error of the operation.
    func source(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> String {
        try await resolver.source(of: self)
    }
}

/// The `File` object: one file of the session folder, with its outline.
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

    /// Resolves `File.symbols`.
    ///
    /// - Returns: Each symbol of the file, in source order.
    /// - Throws: The error of the operation.
    func symbols(context _: CodeContextGraphContext, arguments _: NoArguments) async throws -> [CodeContextGraphSymbol] {
        try await resolver.outline(of: path)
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
}

/// The root resolver of the `codeContext` endpoint over one `CodeContext`
/// and the change log of its index.
struct CodeContextGraphResolver: Sendable {
    /// The `CodeContext` that each query calls.
    let operating: any CodeContextOperating

    /// The session folder: the workspace root of ``operating``.
    let root: WorkspaceRoot

    /// The change log of the index of ``operating``.
    let changeLog: ChangeLog<ChangedIDs>

    /// Resolves `Query.cursor`.
    ///
    /// - Returns: The cursor of the newest change of the index.
    func cursor(context _: CodeContextGraphContext, arguments _: NoArguments) async -> String {
        await changeLog.cursor
    }

    /// Resolves the source stream of `Subscription.changes`.
    ///
    /// - Parameter arguments: The cursor to resume after.
    /// - Returns: The changes after the cursor, or only the new changes when
    ///   there is no cursor. The stream ends with `RESYNC_REQUIRED` when the
    ///   log cannot resume after the cursor.
    func changes(
        context _: CodeContextGraphContext, arguments: CodeContextGraphChangesArguments
    ) async -> ChangeLog<ChangedIDs>.Changes {
        await changeLog.changes(after: arguments.after)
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
        let position = try enginePosition(of: arguments)
        let result = try await operating.hover(
            filePath: position.path, line: position.line, character: position.character)
        return result.contents.isEmpty ? nil : CodeContextGraphHover(text: result.contents)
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
        let position = try enginePosition(of: arguments)
        let result = try await operating.definition(
            filePath: position.path, line: position.line, character: position.character, includeSource: false)
        return result.locations.map { location in
            CodeContextGraphLocation(
                path: location.filePath, line: ToolCoordinates.oneBased(line: location.range.start.line),
                resolver: self)
        }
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
        guard arguments.line >= 1, arguments.column >= 1 else {
            throw CodeContextGraphError.invalidPosition(line: arguments.line, column: arguments.column)
        }
        return CodeContextGraphPosition(
            path: try relativePath(of: arguments.path),
            line: ToolCoordinates.zeroBased(line: arguments.line),
            character: ToolCoordinates.zeroBased(column: arguments.column))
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
        let relative = path.hasPrefix("/") ? root.relativePath(of: URL(fileURLWithPath: path)) : path
        guard let relative, !relative.isEmpty, RelativePath.isSafeRelativePath(relative) else {
            throw CodeContextGraphError.invalidPath(path)
        }
        return relative
    }
}
