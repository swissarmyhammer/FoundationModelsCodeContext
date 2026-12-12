import FoundationModelsExtras
import GraphQL

// The resolvers of the analysis queries of the code graph of the
// `codeContext` endpoint: `grep`, `queryAst` and `blastRadius`.

/// The files that one call of `blastRadius` starts from, and thus the engine
/// method that the call runs.
enum CodeContextGraphBlastRadiusTarget: Equatable, Sendable {
    /// One file that is a path, and an optional symbol of that file.
    case file(String, symbol: String?)

    /// Several paths, or a glob.
    case paths([String])

    /// The changes of the working tree, or of a commit.
    case scope(DiagnosticsScope)

    /// Reads the files that change from the paths, the symbol and the scope,
    /// which the field `blastRadius` and the tool operation `get blastradius`
    /// both take. Each path is read as the session folder reads each path
    /// (`WorkspaceRoot.sessionPath(of:)`) before the rule runs, so that one
    /// path means one file on both surfaces.
    ///
    /// - Parameters:
    ///   - paths: The paths that the call sent, or none.
    ///   - symbol: The symbol that changes in the one path, or `nil`.
    ///   - scope: `working`, or a commit or a `<from>..<to>` range, or `nil`.
    ///   - root: The session folder.
    /// - Returns: One path that is not a glob, with the symbol; several
    ///   paths or a glob; or the scope `working` or a commit. Each path is
    ///   relative to the session folder.
    /// - Throws: `CodeContextGraphError.invalidPath` for a path that is not
    ///   valid, and `CodeContextGraphError.invalidTarget` for no path and no
    ///   scope, for paths and a scope, and for a symbol with no single path.
    static func resolve(
        paths sent: [String], symbol: String?, scope: String?, in root: WorkspaceRoot
    ) throws(CodeContextGraphError) -> CodeContextGraphBlastRadiusTarget {
        var paths: [String] = []
        for path in sent {
            paths.append(try root.sessionPath(of: path))
        }
        switch (paths.first, scope) {
        case (nil, nil):
            throw .invalidTarget(.noTarget)
        case (.some, .some):
            throw .invalidTarget(.pathsAndScope)
        case (nil, .some(let scope)):
            guard symbol == nil else {
                throw .invalidTarget(.symbolNeedsOnePath)
            }
            return .scope(scope == CodeContextGraphBlastRadiusArguments.workingScope ? .workingTree : .sha(scope))
        case (.some(let path), nil):
            if paths.count == 1, !GlobExpansion.isGlob(path) {
                return .file(path, symbol: symbol)
            }
            guard symbol == nil else {
                throw .invalidTarget(.symbolNeedsOnePath)
            }
            return .paths(paths)
        }
    }
}

/// Where the text of one chunk of `grep` is: in the text of its file, or in
/// its own text when the file does not hold it.
private struct CodeContextGraphChunkPlace {
    /// The text that holds the chunk.
    let text: CodeContextGraphFileText

    /// The byte offset of the start of the chunk in ``text``.
    let startByte: Int

    /// The 0-based line of the file of the first line of ``text``.
    let firstLine: Int
}

extension CodeContextGraphResolver {
    /// Resolves `Query.grep`.
    ///
    /// Each match position of each chunk is one match, in the order of the
    /// engine: by file, then by the start of the chunk. The line and the
    /// column are the ones of the file, as the text of the file gives them.
    ///
    /// - Parameter arguments: The pattern, the filters and the page.
    /// - Returns: One page of the matches, with the count of each match.
    /// - Throws: `CodeContextGraphError.invalidPattern` for a pattern that
    ///   does not compile, `CodeContextGraphError.invalidPath` for a glob that
    ///   is not a path in the session folder, `PageError` for a size below 1
    ///   or a text that is not a cursor of the list, and the error of the
    ///   operation.
    func grep(
        context _: CodeContextGraphContext, arguments: CodeContextGraphGrepArguments
    ) async throws -> Page<CodeContextGraphGrepMatch> {
        let glob = try arguments.glob.map { glob in try root.sessionPath(of: glob) }
        let result: GrepCodeResult
        do {
            result = try await operating.grepCode(
                pattern: arguments.pattern, languages: arguments.languages ?? CodeContextDefaults.grepLanguages,
                filePattern: glob, maxResults: Self.allMatches)
        } catch CodeContextError.pattern {
            throw CodeContextGraphError.invalidPattern(arguments.pattern)
        }
        let files = fileTexts(of: Set(result.matches.map(\.filePath)))
        return try CodeContextGraphPaging.page(
            of: result.matches.flatMap { chunk in grepMatches(in: chunk, file: files[chunk.filePath]) },
            id: \.pageID, first: arguments.first, after: arguments.after, list: arguments.list)
    }

    /// Resolves `Query.queryAst`.
    ///
    /// - Parameter arguments: The language, the query, the file and the page.
    /// - Returns: One page of the matches, in the order of the engine, with
    ///   the count of each match.
    /// - Throws: `CodeContextGraphError.invalidASTQuery` for a language with
    ///   no grammar or a query that does not compile,
    ///   `CodeContextGraphError.invalidPath` for a path that is not valid,
    ///   `PageError` for a size below 1 or a text that is not a cursor of the
    ///   list, and the error of the operation.
    func queryAst(
        context _: CodeContextGraphContext, arguments: CodeContextGraphQueryASTArguments
    ) async throws -> Page<CodeContextGraphASTMatch> {
        let file = try arguments.path.map(relativePath(of:))
        let result: QueryASTResult
        do {
            result = try await operating.queryAST(
                language: arguments.language, query: arguments.query,
                options: QueryASTOptions(maxResults: Self.allMatches))
        } catch CodeContextError.query(let reason) {
            throw CodeContextGraphError.invalidASTQuery(reason)
        }
        let kept = QueryAstOperation.matches(of: result, inFile: file)
        let texts = fileTexts(of: Set(kept.map(\.file)))
        return try CodeContextGraphPaging.page(
            of: kept.compactMap { match in texts[match.file].flatMap { text in astMatch(match, in: text) } },
            id: \.pageID, first: arguments.first, after: arguments.after, list: arguments.list(file: file))
    }

    /// Resolves `Query.blastRadius`.
    ///
    /// - Parameter arguments: The files or the scope that change, the symbol
    ///   and the most hops.
    /// - Returns: The files and the symbols that the change can affect.
    /// - Throws: `CodeContextGraphError.invalidTarget` for arguments that do
    ///   not name one set of changed files,
    ///   `CodeContextGraphError.invalidPath` for a path that is not valid, and
    ///   the error of the operation.
    func blastRadius(
        context _: CodeContextGraphContext, arguments: CodeContextGraphBlastRadiusArguments
    ) async throws -> CodeContextGraphBlastRadius {
        let radius = try await GetBlastradiusOperation.run(
            target: blastRadiusTarget(of: arguments),
            maxHops: arguments.maxHops ?? CodeContextDefaults.blastRadiusMaxHops, on: operating)
        return try await graphBlastRadius(of: radius)
    }

    /// Reads the arguments of `blastRadius` as the files that change.
    ///
    /// - Parameter arguments: The arguments.
    /// - Returns: One path that is not a glob, with the symbol; several
    ///   paths or a glob; or the scope `working` or a commit.
    /// - Throws: `CodeContextGraphError.invalidTarget` for no path and no
    ///   scope, for paths and a scope, and for a symbol with no single path;
    ///   `CodeContextGraphError.invalidPath` for a path that is not valid.
    func blastRadiusTarget(of arguments: CodeContextGraphBlastRadiusArguments) throws -> CodeContextGraphBlastRadiusTarget {
        try CodeContextGraphBlastRadiusTarget.resolve(
            paths: arguments.paths ?? [], symbol: arguments.symbol, scope: arguments.scope, in: root)
    }

    /// Gives the files and the symbols of a blast radius of the engine.
    ///
    /// - Parameter radius: The blast radius of the engine.
    /// - Returns: Each file at its first hop, with its first symbol, and each
    ///   symbol one time, in the order of the walk. A symbol that the outline
    ///   of its file does not hold is left out.
    /// - Throws: The error of the operation.
    private func graphBlastRadius(of radius: BlastRadius) async throws -> CodeContextGraphBlastRadius {
        let affected = radius.hops.flatMap { level in level.symbols.map { symbol in (hop: level.hop, symbol: symbol) } }
        let outlines = try await outlineSymbols(ofFiles: Set(affected.map(\.symbol.filePath)))
        let graphSymbol = { (symbol: AffectedSymbol) in
            outlines[symbol.filePath]?.values.filter { outlined in
                outlined.name == symbol.name || outlined.qualifiedName == symbol.name
            }.min { first, second in first.startLine < second.startLine }
        }
        var seenFiles: Set<String> = []
        let files = affected.filter { entry in seenFiles.insert(entry.symbol.filePath).inserted }.map { entry in
            CodeContextGraphBlastRadiusFile(
                path: entry.symbol.filePath, hops: entry.hop, symbol: graphSymbol(entry.symbol), resolver: self)
        }
        var seenSymbols: Set<String> = []
        let symbols = affected.compactMap { entry in graphSymbol(entry.symbol) }.filter { symbol in
            seenSymbols.insert(symbol.id.text).inserted
        }
        return CodeContextGraphBlastRadius(files: files, symbols: symbols)
    }

    /// Reads the text of files of the session folder.
    ///
    /// - Parameter paths: The paths of the files, relative to the session
    ///   folder.
    /// - Returns: The text of each file that can be read, by its path.
    private func fileTexts(of paths: Set<String>) -> [String: CodeContextGraphFileText] {
        Dictionary(
            uniqueKeysWithValues: paths.compactMap { path in
                CodeContextGraphFileText.contents(of: root.url.appending(path: path)).map { text in (path, text) }
            })
    }

    /// Gives the matches of one chunk of `grep`.
    ///
    /// - Parameters:
    ///   - chunk: The chunk, with the byte offset of each match in its text.
    ///   - file: The text of the file of the chunk, or `nil` when the file
    ///     cannot be read.
    /// - Returns: One match for each match position of the chunk.
    private func grepMatches(
        in chunk: GrepCodeMatch, file: CodeContextGraphFileText?
    ) -> [CodeContextGraphGrepMatch] {
        let place = Self.chunkPlace(of: chunk, in: file)
        return chunk.matches.map { match in
            let position = place.text.position(ofByte: place.startByte + match.start)
            return CodeContextGraphGrepMatch(
                path: chunk.filePath, line: ToolCoordinates.oneBased(line: place.firstLine + position.line),
                column: ToolCoordinates.oneBased(column: position.column),
                text: place.text.text(ofLine: position.line) ?? "", resolver: self)
        }
    }

    /// Finds the text of a chunk of `grep`.
    ///
    /// The index keeps the first line of a chunk and not its column, thus the
    /// chunk starts where its first line is on that line of the file. When
    /// the file does not hold the chunk, as a file that changed after the
    /// index read it, the chunk is read in its own text, from column 0 of its
    /// first line.
    ///
    /// - Parameters:
    ///   - chunk: The chunk.
    ///   - file: The text of the file of the chunk, or `nil`.
    /// - Returns: The text that holds the chunk, and where the chunk starts.
    private static func chunkPlace(
        of chunk: GrepCodeMatch, in file: CodeContextGraphFileText?
    ) -> CodeContextGraphChunkPlace {
        let firstLine = String(chunk.text.prefix { character in character != "\n" })
        guard let file, let lineStart = file.byteOffset(ofLine: chunk.startLine),
            let lineText = file.text(ofLine: chunk.startLine), !firstLine.isEmpty,
            let range = lineText.range(of: firstLine)
        else {
            return CodeContextGraphChunkPlace(
                text: CodeContextGraphFileText(chunk.text), startByte: 0, firstLine: chunk.startLine)
        }
        let column = lineText.utf8.distance(from: lineText.startIndex, to: range.lowerBound)
        return CodeContextGraphChunkPlace(text: file, startByte: lineStart + column, firstLine: 0)
    }

    /// Gives the graph match of one match of `queryAst`.
    ///
    /// - Parameters:
    ///   - match: The match, with the byte range of each capture.
    ///   - text: The text of the file of the match.
    /// - Returns: The match, from the start of its first capture to the end
    ///   of its last capture, or `nil` for a match with no capture.
    private func astMatch(_ match: ASTMatch, in text: CodeContextGraphFileText) -> CodeContextGraphASTMatch? {
        guard let start = match.captures.map(\.startByte).min(), let end = match.captures.map(\.endByte).max() else {
            return nil
        }
        let startPosition = text.position(ofByte: start)
        let endPosition = text.position(ofByte: end)
        return CodeContextGraphASTMatch(
            path: match.file, startLine: ToolCoordinates.oneBased(line: startPosition.line),
            startColumn: ToolCoordinates.oneBased(column: startPosition.column),
            endLine: ToolCoordinates.oneBased(line: endPosition.line),
            endColumn: ToolCoordinates.oneBased(column: endPosition.column),
            captures: .array(match.captures.map { capture in Self.captureObject(capture, in: text) }),
            text: text.text(of: start..<end), resolver: self)
    }

    /// Gives the JSON object of one capture of a match of `queryAst`.
    ///
    /// - Parameters:
    ///   - capture: The capture.
    ///   - text: The text of the file of the capture.
    /// - Returns: The object, with `name`, `kind`, `text`, `startLine`,
    ///   `startColumn`, `endLine` and `endColumn`, each line and each column
    ///   1-based.
    private static func captureObject(_ capture: ASTCapture, in text: CodeContextGraphFileText) -> Map {
        let start = text.position(ofByte: capture.startByte)
        let end = text.position(ofByte: capture.endByte)
        return [
            "name": .string(capture.name),
            "kind": .string(capture.kind),
            "text": .string(capture.text),
            "startLine": .number(Number(ToolCoordinates.oneBased(line: start.line))),
            "startColumn": .number(Number(ToolCoordinates.oneBased(column: start.column))),
            "endLine": .number(Number(ToolCoordinates.oneBased(line: end.line))),
            "endColumn": .number(Number(ToolCoordinates.oneBased(column: end.column))),
        ]
    }
}
