import Foundation
import FoundationModelsExtras
import Graphiti
import GraphQL

// The GraphQL schema of the `codeContext` endpoint: the `SymbolKind` enum,
// the `Hover`, `Location`, `Symbol` and `CodeContextChange` object types, the
// arguments, the resolver and the Graphiti API over one `CodeContext` and the
// change log of its index.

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

/// The `Location` object: the file and the line of a definition.
struct CodeContextGraphLocation: Codable, Sendable {
    /// The path of the file, relative to the session folder, or absolute when
    /// the file is not in the folder.
    let path: String

    /// The 1-based line of the start of the definition.
    let line: Int
}

/// The `Symbol` object: one symbol of a file.
struct CodeContextGraphSymbol: Codable, Sendable {
    /// The short name of the symbol.
    let name: String

    /// The kind of the symbol.
    let kind: CodeContextGraphSymbolKind

    /// The 1-based first line of the symbol.
    let startLine: Int

    /// The 1-based last line of the symbol.
    let endLine: Int

    /// Makes the object of one symbol of the index.
    ///
    /// - Parameter symbol: The symbol, with 0-based lines.
    init(_ symbol: SymbolLocation) {
        name = symbol.name
        kind = CodeContextGraphSymbolKind(symbol.kind)
        startLine = ToolCoordinates.oneBased(line: symbol.startLine)
        endLine = ToolCoordinates.oneBased(line: symbol.endLine)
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
                path: location.filePath, line: ToolCoordinates.oneBased(line: location.range.start.line))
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
        let path = try relativePath(of: arguments.path)
        return try await operating.listSymbols(file: path).symbols.map(CodeContextGraphSymbol.init)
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
