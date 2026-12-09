import FoundationModelsExtras

// The resolvers of the nodes of the code graph of the `codeContext` endpoint:
// `Query.file(path:)`, `Query.symbol(name:first:after:)`, and the edges
// `CodeFile.symbols`, `Symbol.source` and `Location.symbol`.

extension CodeContextGraphResolver {
    /// The most matches that a lookup reads, so that the pages cut from the
    /// whole list: of the tier that resolves a name, or of the
    /// implementations of a symbol.
    static let allMatches = Int.max

    /// Resolves `Query.file`.
    ///
    /// - Parameter arguments: The file.
    /// - Returns: The file, or `nil` when the index does not know the path.
    /// - Throws: `CodeContextGraphError.invalidPath` for a path that is not
    ///   valid, and the error of the operation.
    func file(
        context _: CodeContextGraphContext, arguments: CodeContextGraphFileArguments
    ) async throws -> CodeContextGraphFile? {
        let path = try relativePath(of: arguments.path)
        guard try await operating.isIndexed(file: path) else {
            return nil
        }
        return CodeContextGraphFile(path: path, resolver: self)
    }

    /// Resolves `Query.symbol`.
    ///
    /// The symbols are the matches of the first tier of the lookup by name
    /// that matches (see `SymbolOps.getSymbol(store:query:maxResults:)`), the
    /// best match first.
    ///
    /// - Parameter arguments: The name, the size of the page and the cursor.
    /// - Returns: One page of the symbols.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func symbol(
        context _: CodeContextGraphContext, arguments: CodeContextGraphSymbolArguments
    ) async throws -> Page<CodeContextGraphSymbol> {
        let matches = try await operating.getSymbol(query: arguments.name, maxResults: Self.allMatches).symbols
        return try CodeContextGraphPaging.page(
            of: matches.map { match in CodeContextGraphSymbol(match, resolver: self) }, id: \.id.text,
            first: arguments.first, after: arguments.after, list: arguments.list)
    }

    /// Gives the outline of a file.
    ///
    /// - Parameter path: The path of the file, relative to the session
    ///   folder.
    /// - Returns: Each symbol of the file, in source order.
    /// - Throws: The error of the operation.
    func outline(of path: String) async throws -> [CodeContextGraphSymbol] {
        try await operating.listSymbols(file: path).symbols.map { symbol in
            CodeContextGraphSymbol(symbol, resolver: self)
        }
    }

    /// Gives the source text of a symbol: the text of the match of the lookup
    /// of its qualified name in its file at its first line.
    ///
    /// - Parameter symbol: The symbol.
    /// - Returns: The source text, empty when the index holds no text for the
    ///   symbol (a symbol that only a language server gave) or when the
    ///   symbol left the index.
    /// - Throws: The error of the operation.
    func source(of symbol: CodeContextGraphSymbol) async throws -> String {
        let matches = try await operating.getSymbol(query: symbol.qualifiedName, maxResults: Self.allMatches).symbols
        let match = matches.first { match in
            match.filePath == symbol.path && ToolCoordinates.oneBased(line: match.startLine) == symbol.startLine
        }
        return match?.text ?? ""
    }

    /// Gives the narrowest symbol of a file that holds a line.
    ///
    /// - Parameters:
    ///   - path: The path of the file.
    ///   - line: The 0-based line.
    /// - Returns: The symbol, or `nil` when no symbol of the index holds the
    ///   line.
    /// - Throws: The error of the operation.
    func narrowestSymbol(inFile path: String, holding line: Int) async throws -> CodeContextGraphSymbol? {
        let symbols = try await operating.listSymbols(file: path).symbols
        return Self.narrowestSymbol(in: symbols, holding: line).map { symbol in
            CodeContextGraphSymbol(symbol, resolver: self)
        }
    }

    /// Gives the narrowest symbol that holds a line: a method in a type is
    /// narrower than the type.
    ///
    /// - Parameters:
    ///   - symbols: The symbols of one file.
    ///   - line: The 0-based line.
    /// - Returns: The symbol with the fewest lines that holds `line`, or `nil`
    ///   when no symbol holds it.
    static func narrowestSymbol(in symbols: [SymbolLocation], holding line: Int) -> SymbolLocation? {
        symbols.filter { symbol in symbol.startLine <= line && line <= symbol.endLine }.min { first, second in
            first.endLine - first.startLine < second.endLine - second.startLine
        }
    }
}
