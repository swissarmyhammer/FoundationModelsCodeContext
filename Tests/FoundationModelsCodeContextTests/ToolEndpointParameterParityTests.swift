import FoundationModelsExtras
import GraphQL
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Rule 1 of the catalog contract: a tool operation and the fields of the
/// `codeContext` endpoint that do its work have the same parameter names and
/// the same aliases.
///
/// The endpoint is strict: a field has one name for each argument and no
/// alias. Thus the rule reads as follows. Each argument of the fields of an
/// operation is the name or an alias of a parameter of the operation
/// (``everyEndpointArgumentIsAToolSpelling()``), and each parameter of the
/// operation is an argument of those fields, or a parameter that the endpoint
/// reaches in another way and that ``endpointReachesInAnotherWay`` names
/// (``everyToolParameterIsAnEndpointArgument()``). A parameter and its
/// argument also have one shape: a list in both, or a scalar in both
/// (``everyToolParameterHasTheShapeOfItsEndpointArgument()``).
struct ToolEndpointParameterParityTests {
    // MARK: - Constants

    /// The root type of the queries of the endpoint.
    private static let queryType = "Query"

    /// The name of the page-size argument of the endpoint.
    private static let firstArgument = "first"

    /// The name of the page-cursor argument of the endpoint.
    private static let afterArgument = "after"

    /// The fields of the endpoint that make the call of each operation of the
    /// package, by the op string. A coordinate is `<Type>.<field>`, which
    /// gives each argument of the field, `<Type>.<field>.<argument>`, which
    /// gives one argument, or the name of an input type, which gives each
    /// field of the input.
    private static let endpointHomes: [String: [String]] = [
        "search code": ["Query.searchCode"],
        "search symbols": ["Query.searchSymbols"],
        "detect projects": ["Query.projects"],
        "get symbol": ["Query.symbol"],
        "list symbol": ["Query.symbols"],
        "get callgraph": ["Query.symbol.name", "Symbol.callers"],
        "get blastradius": ["Query.blastRadius"],
        "grep code": ["Query.grep"],
        "find duplicates": ["Query.findDuplicates"],
        "query ast": ["Query.queryAst"],
        "get hover": ["Query.hover"],
        "get definition": ["Query.definition"],
        "get type_definition": ["Query.position"],
        "get references": ["Query.position", "Position.references"],
        "get implementations": ["Query.position", "Position.implementations"],
        "get inbound_calls": ["Query.position"],
        "get code_actions": ["Query.position", "Position.codeActions"],
        "get rename_edits": ["Query.position", "Position.renameEdits"],
        "search workspace_symbol": ["Query.workspaceSymbols"],
        "get diagnostics": ["Query.file", "CodeFile.diagnostics"],
        "get status": ["Query.status"],
        "get lsp_status": ["Query.lspStatus"],
        "stop lsp": ["Mutation.stopLsp"],
        "start lsp": ["Mutation.startLsp"],
        "rebuild index": ["RebuildIndexInput"],
    ]

    /// The parameters of a tool operation that the endpoint reaches in
    /// another way, each with the reason. A parameter that is not here is an
    /// argument of the fields of its operation.
    private static let endpointReachesInAnotherWay: [String: [String]] = [
        // A place is a node of the graph: the endpoint finds a symbol with `symbol(name:)` and reads its `source`.
        "get definition": ["symbol", "includeSource"],
        "get type_definition": ["symbol", "includeSource"],
        "get hover": ["symbol"],
        "get references": ["symbol"],
        "get implementations": ["symbol", "includeSource"],
        "get inbound_calls": ["symbol"],
        "get code_actions": [],
        "get rename_edits": ["symbol"],
        // The two edges `callers` and `callees` are the two directions.
        "get callgraph": ["direction"],
        // A file node has its own diagnostics: a scope of files is not a field of a file.
        "get diagnostics": ["scope", "sha"],
    ]

    // MARK: - Reading

    /// The names that make a spelling comparable, as the resolver of the tool
    /// makes it: all lowercase, with no `_` and no `-`.
    ///
    /// - Parameter name: A parameter name, or an alias of one.
    /// - Returns: The comparable form of `name`.
    private static func normalized(_ name: String) -> String {
        name.lowercased().filter { $0 != "_" && $0 != "-" }
    }

    /// The descriptor of each operation of the package, by its op string.
    private static func descriptors() -> [String: OperationDescriptor] {
        let all = CodeContextGraph.markOperationSets.flatMap { set in
            OperationDescriptor.descriptors(of: set.operations)
        }
        return Dictionary(all.map { descriptor in (descriptor.opString, descriptor) }) { first, _ in first }
    }

    /// The argument names of the endpoint at one coordinate.
    ///
    /// - Parameters:
    ///   - coordinate: See ``endpointHomes``.
    ///   - schema: The schema of the endpoint.
    /// - Returns: The names of the arguments, or of the fields of the input.
    private static func arguments(at coordinate: String, in schema: GraphQLSchema) throws -> [String] {
        let parts = coordinate.split(separator: ".").map(String.init)
        if parts.count == 1 {
            let input = try #require(schema.typeMap[coordinate] as? GraphQLInputObjectType)
            return Array(try input.fields().keys)
        }
        let type = try #require(schema.typeMap[parts[0]] as? GraphQLObjectType)
        let field = try #require(try type.fields()[parts[1]], "The endpoint has no field \(coordinate).")
        let names = Array(field.args.keys)
        return parts.count == 3 ? names.filter { name in name == parts[2] } : names
    }

    /// The comparable spellings of a parameter: its name and its aliases.
    private static func spellings(of parameter: OperationParameterDescriptor) -> Set<String> {
        Set(([parameter.name] + parameter.aliases).map(normalized))
    }

    /// The argument names of the endpoint at the fields of an operation.
    private static func endpointArguments(of opString: String, in schema: GraphQLSchema) throws -> Set<String> {
        let homes = try #require(endpointHomes[opString])
        return Set(try homes.flatMap { home in try arguments(at: home, in: schema) })
    }

    /// The argument names of the endpoint at one coordinate whose type is a
    /// list, and those whose type is a scalar.
    ///
    /// - Parameters:
    ///   - coordinate: See ``endpointHomes``.
    ///   - schema: The schema of the endpoint.
    /// - Returns: The comparable names of the arguments that are lists, and of
    ///   the arguments that are not.
    private static func shapes(
        at coordinate: String, in schema: GraphQLSchema
    ) throws -> (lists: Set<String>, scalars: Set<String>) {
        let parts = coordinate.split(separator: ".").map(String.init)
        guard parts.count > 1 else {
            return ([], Set(try arguments(at: coordinate, in: schema).map(normalized)))
        }
        let type = try #require(schema.typeMap[parts[0]] as? GraphQLObjectType)
        let field = try #require(try type.fields()[parts[1]], "The endpoint has no field \(coordinate).")
        let named = field.args.filter { name, _ in parts.count == 2 || name == parts[2] }
        let lists = named.filter { _, argument in isList(argument.type) }.keys
        return (Set(lists.map(normalized)), Set(named.keys.filter { !lists.contains($0) }.map(normalized)))
    }

    /// Whether a type of the endpoint is a list, with or without `!`.
    private static func isList(_ type: GraphQLType) -> Bool {
        if let required = type as? GraphQLNonNull {
            return isList(required.ofType)
        }
        return type is GraphQLList
    }

    // MARK: - Tests

    @Test
    func everyOperationHasAnEndpointHome() {
        #expect(Set(Self.endpointHomes.keys) == Set(Self.descriptors().keys))
    }

    /// An argument of a field of the endpoint is a name or an alias of a
    /// parameter of its operation, so a call with the spelling of the
    /// endpoint reaches the operation. The page cursor `after` of a list that
    /// the operation does not page is the one argument that a tool with no
    /// cursor does not read: the operation gives its first `first` items.
    @Test
    func everyEndpointArgumentIsAToolSpelling() throws {
        let schema = try CodeContextGraph.schemaParts().executableSchema
        let descriptors = Self.descriptors()
        let missing = try Self.endpointHomes.keys.sorted().flatMap { opString -> [String] in
            let parameters = try #require(descriptors[opString]).parameters
            let spelled = parameters.reduce(into: Set<String>()) { names, parameter in
                names.formUnion(Self.spellings(of: parameter))
            }
            let pagesNoList = !spelled.contains(Self.normalized(Self.afterArgument))
            return try Self.endpointArguments(of: opString, in: schema).sorted().compactMap { argument in
                spelled.contains(Self.normalized(argument))
                    || (argument == Self.afterArgument && pagesNoList) ? nil : "\(opString): \(argument)"
            }
        }
        #expect(missing == [])
    }

    /// A parameter of a tool operation is an argument of the fields of its
    /// operation, by its name or by one of its aliases, or the endpoint
    /// reaches it in another way.
    @Test
    func everyToolParameterIsAnEndpointArgument() throws {
        let schema = try CodeContextGraph.schemaParts().executableSchema
        let descriptors = Self.descriptors()
        let missing = try Self.endpointHomes.keys.sorted().flatMap { opString -> [String] in
            let arguments = Set(try Self.endpointArguments(of: opString, in: schema).map(Self.normalized))
            let other = Set(Self.endpointReachesInAnotherWay[opString] ?? [])
            return try #require(descriptors[opString]).parameters.compactMap { parameter in
                other.contains(parameter.name) || !Self.spellings(of: parameter).isDisjoint(with: arguments)
                    ? nil : "\(opString): \(parameter.name)"
            }
        }
        #expect(missing == [])
    }

    /// A parameter of a tool operation and its argument of the endpoint have
    /// one shape: a list in both, or a scalar in both. The endpoint takes
    /// `paths` of `blastRadius` as a list, so the tool takes it as a list.
    @Test
    func everyToolParameterHasTheShapeOfItsEndpointArgument() throws {
        let schema = try CodeContextGraph.schemaParts().executableSchema
        let descriptors = Self.descriptors()
        let differing = try Self.endpointHomes.keys.sorted().flatMap { opString -> [String] in
            let shapes = try Self.endpointHomes[opString, default: []].map { home in try Self.shapes(at: home, in: schema) }
            let lists = shapes.reduce(into: Set<String>()) { names, shape in names.formUnion(shape.lists) }
            let scalars = shapes.reduce(into: Set<String>()) { names, shape in names.formUnion(shape.scalars) }
            return try #require(descriptors[opString]).parameters.compactMap { parameter in
                let spelled = Self.spellings(of: parameter)
                let isListParameter: Bool
                if case .array = parameter.type { isListParameter = true } else { isListParameter = false }
                let mismatch = isListParameter ? !spelled.isDisjoint(with: scalars) : !spelled.isDisjoint(with: lists)
                return mismatch ? "\(opString): \(parameter.name)" : nil
            }
        }
        #expect(differing == [])
    }
}
