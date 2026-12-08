import FoundationModelsExtras

// The resolvers of the navigation edges of the code graph of the
// `codeContext` endpoint: `Query.position(path:line:column:)`, and the
// `hover`, `definition`, `typeDefinition`, `references`, `implementations`,
// `callers` and `callees` edges that `Position` and `Symbol` share. The root
// `hover` and `definition` call the same functions.

/// Which way a walk of the call graph of a symbol goes.
enum CodeContextGraphCallWalk: Sendable {
    /// From a symbol to the symbols that call it.
    case callers

    /// From a symbol to the symbols that it calls.
    case callees

    /// The direction of the walk of the call graph.
    var direction: CallGraphDirection {
        switch self {
        case .callers: .inbound
        case .callees: .outbound
        }
    }

    /// Gives the symbol that an edge of the walk reaches.
    ///
    /// - Parameter edge: An edge of the walk.
    /// - Returns: The caller of the edge for `callers`, and the callee for
    ///   `callees`.
    func reachedNode(of edge: CallGraphEdge) -> CallGraphNode {
        switch self {
        case .callers: edge.caller
        case .callees: edge.callee
        }
    }
}

/// One symbol of a walk of the call graph at its first hop: the node and the
/// edge that reached it first.
struct CodeContextGraphCallHop: Sendable {
    /// The symbol that the walk reached.
    let node: CallGraphNode

    /// The first edge of the walk that reached the symbol.
    let edge: CallGraphEdge

    /// The hop of the edge. The first hop is 1.
    var depth: Int {
        edge.depth
    }
}

/// The key of a symbol of an outline: its file and its 0-based first line,
/// the key that `SymbolOps.listSymbols(store:file:)` merges its layers by.
private struct CodeContextGraphSymbolKey: Hashable {
    /// The path of the file of the symbol.
    let path: String

    /// The 0-based first line of the symbol.
    let startLine: Int
}

extension CodeContextGraphResolver {
    /// The depth of a walk of calls when the call gives none.
    static let defaultCallDepth = 1

    /// Resolves `Query.position`.
    ///
    /// With no column, the column is the one that
    /// `CodeContextOperating.resolvePosition(filePath:line:character:symbol:)`
    /// finds on the line, as the position tools do.
    ///
    /// - Parameter arguments: The file, the 1-based line and the optional
    ///   1-based column.
    /// - Returns: The position, or `nil` when the index does not know the
    ///   file.
    /// - Throws: `CodeContextGraphError` for a path or a position that is not
    ///   valid, and the error of the operation.
    func position(
        context _: CodeContextGraphContext, arguments: CodeContextGraphPositionNodeArguments
    ) async throws -> CodeContextGraphPositionNode? {
        try Self.checkPosition(line: arguments.line, column: arguments.column)
        let path = try relativePath(of: arguments.path)
        guard try await operating.isIndexed(file: path) else {
            return nil
        }
        let resolved = await operating.resolvePosition(
            filePath: path, line: ToolCoordinates.zeroBased(line: arguments.line),
            character: arguments.column.map(ToolCoordinates.zeroBased(column:)), symbol: nil)
        return CodeContextGraphPositionNode(
            CodeContextGraphPosition(path: path, line: resolved.line, character: resolved.character), resolver: self)
    }

    /// Gives the position of the name of a symbol: the name on its first
    /// line, as `CodeContextOperating.resolvePosition(filePath:line:character:symbol:)`
    /// finds it.
    ///
    /// - Parameter symbol: The symbol.
    /// - Returns: The position in the coordinates of the engine.
    func enginePosition(of symbol: CodeContextGraphSymbol) async -> CodeContextGraphPosition {
        let resolved = await operating.resolvePosition(
            filePath: symbol.path, line: ToolCoordinates.zeroBased(line: symbol.startLine), character: nil,
            symbol: symbol.name)
        return CodeContextGraphPosition(path: symbol.path, line: resolved.line, character: resolved.character)
    }

    /// Gives the hover text at a position.
    ///
    /// - Parameter position: The position in the coordinates of the engine.
    /// - Returns: The hover text, or `nil` when no layer has data.
    /// - Throws: The error of the operation.
    func hoverText(at position: CodeContextGraphPosition) async throws -> CodeContextGraphHover? {
        let result = try await operating.hover(
            filePath: position.path, line: position.line, character: position.character)
        return result.contents.isEmpty ? nil : CodeContextGraphHover(text: result.contents)
    }

    /// Gives the location of each definition of the symbol at a position.
    ///
    /// - Parameter position: The position in the coordinates of the engine.
    /// - Returns: The locations, empty when no layer has data.
    /// - Throws: The error of the operation.
    func definitionLocations(at position: CodeContextGraphPosition) async throws -> [CodeContextGraphLocation] {
        let result = try await operating.definition(
            filePath: position.path, line: position.line, character: position.character, includeSource: false)
        return locations(of: result.locations)
    }

    /// Gives the location of each definition of the type of the symbol at a
    /// position.
    ///
    /// - Parameter position: The position in the coordinates of the engine.
    /// - Returns: The locations, empty when no layer has data.
    /// - Throws: The error of the operation.
    func typeDefinitionLocations(at position: CodeContextGraphPosition) async throws -> [CodeContextGraphLocation] {
        let result = try await operating.typeDefinition(
            filePath: position.path, line: position.line, character: position.character, includeSource: false)
        return locations(of: result.locations)
    }

    /// Gives one page of the places that use the symbol at a position.
    ///
    /// - Parameters:
    ///   - position: The position in the coordinates of the engine.
    ///   - arguments: The page and whether the declaration counts.
    /// - Returns: The page, in the order of the engine.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func referencePage(
        at position: CodeContextGraphPosition, arguments: CodeContextGraphReferencesArguments
    ) async throws -> Page<CodeContextGraphLocation> {
        let result = try await operating.references(
            filePath: position.path, line: position.line, character: position.character,
            includeDeclaration: arguments.holdsDeclaration, maxResults: nil)
        let references = result.references.map { reference in
            CodeContextGraphLocation(path: reference.filePath, range: reference.range, resolver: self)
        }
        return try CodeContextGraphPaging.page(
            of: references, id: \.pageID, first: arguments.first, after: arguments.after,
            list: arguments.list(at: position))
    }

    /// Gives one page of the implementations of the symbol at a position.
    ///
    /// - Parameters:
    ///   - position: The position in the coordinates of the engine.
    ///   - arguments: The page.
    /// - Returns: The page, in the order of the engine.
    /// - Throws: `PageError` for a size below 1 or a text that is not a
    ///   cursor of the list, and the error of the operation.
    func implementationPage(
        at position: CodeContextGraphPosition, arguments: CodeContextGraphImplementationsArguments
    ) async throws -> Page<CodeContextGraphLocation> {
        let result = try await operating.implementations(
            filePath: position.path, line: position.line, character: position.character, includeSource: false,
            maxResults: Self.allMatches)
        return try CodeContextGraphPaging.page(
            of: locations(of: result.implementations), id: \.pageID, first: arguments.first, after: arguments.after,
            list: arguments.list(at: position))
    }

    /// Gives each symbol that calls the symbol at a position, at the first
    /// hop.
    ///
    /// - Parameter position: The position in the coordinates of the engine.
    /// - Returns: One edge for each caller, with the first call of the caller.
    ///   A caller that the outline of its file does not hold, as a file out of
    ///   the folder, is left out.
    /// - Throws: The error of the operation.
    func inboundCallEdges(at position: CodeContextGraphPosition) async throws -> [CodeContextGraphCallEdge] {
        let calls = try await operating.inboundCalls(
            filePath: position.path, line: position.line, character: position.character
        ).calls
        let symbols = try await outlineSymbols(ofFiles: Set(calls.map(\.filePath)))
        return calls.compactMap { call in
            symbols[CodeContextGraphSymbolKey(path: call.filePath, startLine: call.range.start.line)].map { symbol in
                CodeContextGraphCallEdge(
                    symbol: symbol, depth: Self.defaultCallDepth,
                    location: CodeContextGraphLocation(
                        path: call.filePath, range: call.callSites.first ?? call.range, resolver: self))
            }
        }
    }

    /// Walks the call graph of a symbol.
    ///
    /// Each symbol is given one time, at its first and shallowest hop, thus a
    /// cycle ends the walk. The symbol itself is given when the walk reaches
    /// it again, as a recursive function is its own caller.
    ///
    /// - Parameters:
    ///   - symbol: The symbol to walk from.
    ///   - walk: Which way the walk goes.
    ///   - depth: The most hops, or `nil` for one. The call graph clamps it
    ///     to 1 through 5.
    /// - Returns: One edge for each symbol that the walk reaches, in the
    ///   order of the walk. A symbol that has no row of the call graph has no
    ///   edge, thus the list is empty.
    /// - Throws: The error of the operation.
    func callEdges(
        of symbol: CodeContextGraphSymbol, walking walk: CodeContextGraphCallWalk, depth: Int?
    ) async throws -> [CodeContextGraphCallEdge] {
        guard let graph = try await callGraph(of: symbol, walking: walk, depth: depth ?? Self.defaultCallDepth) else {
            return []
        }
        let hops = Self.firstHops(of: graph, walking: walk)
        let symbols = try await outlineSymbols(ofFiles: Set(hops.map(\.node.filePath)))
        return hops.compactMap { hop in
            symbols[CodeContextGraphSymbolKey(path: hop.node.filePath, startLine: hop.node.startLine)].map { reached in
                CodeContextGraphCallEdge(symbol: reached, depth: hop.depth, location: callLocation(of: hop.edge))
            }
        }
    }

    /// Gives the first hop of each symbol that a walk of a call graph
    /// reaches.
    ///
    /// The edges of a walk are in breadth-first order, thus the first edge
    /// that reaches a symbol is at its shallowest hop. The walk keeps the edge
    /// that closes a cycle, thus the root is given when an edge reaches it.
    ///
    /// - Parameters:
    ///   - graph: The call graph of a walk.
    ///   - walk: Which way the walk went.
    /// - Returns: One hop for each symbol, in the order of the walk.
    static func firstHops(of graph: CallGraph, walking walk: CodeContextGraphCallWalk) -> [CodeContextGraphCallHop] {
        var reached: Set<Int64> = []
        return graph.edges.compactMap { edge in
            let node = walk.reachedNode(of: edge)
            guard reached.insert(node.symbolID).inserted else {
                return nil
            }
            return CodeContextGraphCallHop(node: node, edge: edge)
        }
    }

    /// Walks the call graph from the row of a symbol.
    ///
    /// The walk starts from the narrowest row that holds the start of the
    /// symbol. The row must start at the first line of the symbol: else the
    /// symbol has no row, and the narrowest row is a symbol that holds it.
    ///
    /// - Parameters:
    ///   - symbol: The symbol.
    ///   - walk: Which way the walk goes.
    ///   - depth: The most hops.
    /// - Returns: The call graph, or `nil` when the symbol has no row of the
    ///   call graph: no call reaches it and it makes no call.
    /// - Throws: The error of the operation.
    private func callGraph(
        of symbol: CodeContextGraphSymbol, walking walk: CodeContextGraphCallWalk, depth: Int
    ) async throws -> CallGraph? {
        let startLine = ToolCoordinates.zeroBased(line: symbol.startLine)
        let graph: CallGraph
        do {
            graph = try await operating.callGraph(
                of: "\(symbol.path):\(startLine):\(symbol.startColumn)", direction: walk.direction, maxDepth: depth)
        } catch CodeContextError.notFound {
            // No row of the call graph holds the symbol: it has no edge.
            return nil
        }
        guard graph.root.filePath == symbol.path, graph.root.startLine == startLine else {
            return nil
        }
        return graph
    }

    /// Gives the location of the call that makes an edge: the first call site
    /// in the file of the caller, or the first line of the caller when the
    /// layer recorded no call site.
    ///
    /// - Parameter edge: The edge.
    /// - Returns: The location.
    private func callLocation(of edge: CallGraphEdge) -> CodeContextGraphLocation {
        guard let site = edge.callSites.first else {
            return CodeContextGraphLocation(path: edge.caller.filePath, line: edge.caller.startLine, column: 0, resolver: self)
        }
        return CodeContextGraphLocation(path: edge.caller.filePath, range: site, resolver: self)
    }

    /// Gives the symbols of the outlines of files, by their file and their
    /// first line.
    ///
    /// - Parameter paths: The paths of the files.
    /// - Returns: Each symbol of the files. A symbol that left the index
    ///   between the walk and this read is not in it.
    /// - Throws: The error of the operation.
    private func outlineSymbols(
        ofFiles paths: Set<String>
    ) async throws -> [CodeContextGraphSymbolKey: CodeContextGraphSymbol] {
        var symbols: [CodeContextGraphSymbolKey: CodeContextGraphSymbol] = [:]
        for path in paths {
            for symbol in try await operating.listSymbols(file: path).symbols {
                symbols[CodeContextGraphSymbolKey(path: symbol.filePath, startLine: symbol.startLine)] =
                    CodeContextGraphSymbol(symbol, resolver: self)
            }
        }
        return symbols
    }

    /// Gives the location of each place that an operation gave.
    ///
    /// - Parameter places: The places, with 0-based ranges.
    /// - Returns: The locations, in the same order.
    private func locations(of places: [DefinitionLocation]) -> [CodeContextGraphLocation] {
        places.map { place in CodeContextGraphLocation(path: place.filePath, range: place.range, resolver: self) }
    }
}
