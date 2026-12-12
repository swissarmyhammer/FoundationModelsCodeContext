import FoundationModels
import Operations

/// The `get blastradius` operation, a field of the group `code`.
///
/// It finds the symbols and the files that a change can affect. The change is
/// one or more paths or globs (one symbol of the file only for exactly one
/// path that is not a glob), each file that the working tree changes, or the
/// files that a commit changes. The
/// `blastRadius` query of the `codeContext` endpoint takes the same
/// parameters and runs the same call.
@Generable
@Operation(
    verb: "get",
    noun: "blastradius",
    description:
        "Find the symbols and the files that a change can affect. Give the files that change (`paths`: one or more paths or globs; `symbol` only with exactly one path that is not a glob), or a scope: `working` (each file that the working tree changes), or a commit or a `<from>..<to>` range.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetBlastradiusOperation {
    /// The files that change, or the globs of the files that change: the
    /// `paths` of the endpoint. Not with `scope`.
    @Guide(description: ParameterGuide.blastRadiusPaths)
    @OperationParam(aliases: ["file", "path", "filePath", "filename"])
    var paths: [String]?

    /// The symbol inside the file that changes, or `nil` for all the symbols
    /// of the file. Only for one path that is not a glob.
    @Guide(description: ParameterGuide.graphSymbol)
    @OperationParam(aliases: ["name"])
    var symbol: String?

    /// The scope of the change: the working tree, or a commit or a range. Not
    /// with `paths`.
    @Guide(description: ParameterGuide.blastRadiusScope)
    @OperationParam(aliases: ["mode", "sha", "ref", "commit", "revision", "range"])
    var scope: String?

    /// The maximum number of call-edge hops, or `nil` for the default.
    @Guide(description: "The maximum number of call-edge hops to walk from the changed symbols.")
    @OperationParam(aliases: ["hops", "depth"])
    var maxHops: Int?
}

extension GetBlastradiusOperation {
    /// The engine call of the operation. The `blastRadius` query of the
    /// `codeContext` endpoint makes the same call, thus the field and the
    /// operation are one action.
    ///
    /// - Parameters:
    ///   - target: The files that change.
    ///   - maxHops: The most call-edge hops.
    ///   - operating: The operations of the workspace.
    /// - Returns: The files and the symbols that the change can affect.
    /// - Throws: The error of the walk, and `CancellationError`.
    static func run(
        target: CodeContextGraphBlastRadiusTarget, maxHops: Int, on operating: any CodeContextOperating
    ) async throws -> BlastRadius {
        switch target {
        case .file(let path, let symbol):
            return try await operating.blastRadius(file: path, symbol: symbol, maxHops: maxHops)
        case .paths(let paths):
            return try await operating.blastRadius(paths: paths, maxHops: maxHops)
        case .scope(let scope):
            return try await operating.blastRadius(scope: scope, maxHops: maxHops)
        }
    }

    /// Calls `blastRadius(file:symbol:maxHops:)` for exactly one path that is
    /// not a glob, `blastRadius(paths:maxHops:)` for several paths or a glob,
    /// or `blastRadius(scope:maxHops:)` for the working tree or a commit.
    ///
    /// `paths` and `scope` are the `paths` and the `scope` of the endpoint,
    /// and the same rule reads them (`CodeContextGraphBlastRadiusTarget`),
    /// each path as the endpoint reads it: no `paths` and no `scope`, both of
    /// them, and a `symbol` for more than one path or a glob, each give a
    /// corrective message, and the engine call does not run. A path that is
    /// not in the session folder gives `INVALID_PATH`, and a `maxHops` below 1
    /// does not reach the engine as a count: the engine clamps it.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<BlastRadius> {
        let target: CodeContextGraphBlastRadiusTarget
        do throws(CodeContextGraphError) {
            target = try .resolve(paths: paths ?? [], symbol: symbol, scope: scope, in: context.root)
        } catch {
            return Self.refusal(of: error)
        }
        let hops = maxHops ?? CodeContextDefaults.blastRadiusMaxHops
        return try await ToolSupport.outcome {
            try await Self.run(target: target, maxHops: hops, on: context.operating)
        }
    }

    /// Gives the outcome of a refusal of the one rule of the files that
    /// change: the message of the endpoint for parameters that do not name
    /// one set of files, or the shared code of a path that is not in the
    /// session folder.
    ///
    /// - Parameter error: The refusal.
    /// - Returns: A corrective message for `INVALID_TARGET`, else the coded
    ///   answer of the error.
    private static func refusal(of error: CodeContextGraphError) -> ToolOutcome<BlastRadius> {
        if case .invalidTarget(let problem) = error {
            return .corrective(problem.message)
        }
        return .coded(error)
    }
}

extension GetBlastradiusOperation {
    /// Each spelling of the parameter `paths`, as `normalizedSpelling(_:)`
    /// reads it: the name and the aliases of the parameter.
    private static let pathsSpellings: Set<String> = ["paths", "file", "path", "filepath", "filename"]

    /// Gives a payload in which a bare text for `paths` is a list of one
    /// path. The parameter is a list, and a model that has one path often
    /// sends it as a text, so the decoding of the operation would refuse it.
    ///
    /// - Parameter arguments: The payload of a call.
    /// - Returns: For a call of `get blastradius`, the payload that the
    ///   operation decodes: each spelling of `paths` that holds a text holds
    ///   a list of that text. Any other payload stays as it is.
    static func wrappingBarePaths(in arguments: GeneratedContent) -> GeneratedContent {
        let payload = ParameterReader.payload(of: arguments)
        guard case .structure(let properties, let orderedKeys) = payload.kind, namesThisOperation(properties) else {
            return arguments
        }
        let pairs = orderedKeys.compactMap { key in properties[key].map { value in (key, wrapped(value, forKey: key)) } }
        return GeneratedContent(properties: pairs, uniquingKeysWith: { first, _ in first })
    }

    /// Whether the `op` of a payload names this operation, in the order of
    /// the verb and the noun or the reverse, as the resolver forgives it.
    private static func namesThisOperation(_ properties: [String: GeneratedContent]) -> Bool {
        let named = properties.first { key, _ in normalizedSpelling(key) == "op" }
        guard let name = try? named?.value.value(String.self) else {
            return false
        }
        let spelling = normalizedSpelling(name)
        return [verb + noun, noun + verb].contains(spelling)
    }

    /// Gives the value of one field, as a list when the field spells `paths`
    /// and holds a text.
    private static func wrapped(_ value: GeneratedContent, forKey key: String) -> GeneratedContent {
        guard pathsSpellings.contains(normalizedSpelling(key)), case .string = value.kind else {
            return value
        }
        return GeneratedContent(elements: [value])
    }

    /// The key as the resolver compares it: lowercase letters and digits
    /// only.
    private static func normalizedSpelling(_ key: String) -> String {
        String(key.lowercased().filter { character in character.isLetter || character.isNumber })
    }
}
