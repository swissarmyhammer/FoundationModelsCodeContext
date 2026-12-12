import FoundationModels
import Operations

/// The `get blastradius` operation, a field of the group `code`.
///
/// It finds the symbols and the files that a change can affect. The change is
/// one file or one symbol of that file, the files of a glob, each file that
/// the working tree changes, or the files that a commit changes. The
/// `blastRadius` query of the `codeContext` endpoint takes the same
/// parameters and runs the same call.
@Generable
@Operation(
    verb: "get",
    noun: "blastradius",
    description:
        "Find the symbols and the files that a change can affect. Give the files that change (`file`: one file, or one symbol of that file, or a glob), or a scope: `working` (each file that the working tree changes), or a commit or a `<from>..<to>` range.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetBlastradiusOperation {
    /// The file that changes, or the glob of the files that change. Not with
    /// `scope`.
    @Guide(description: ParameterGuide.blastRadiusFile)
    @OperationParam(aliases: ["paths", "path", "filePath", "filename"])
    var file: String?

    /// The symbol inside `file` that changes, or `nil` for all the symbols of
    /// the file. Only for a `file` that is one path.
    @Guide(description: ParameterGuide.graphSymbol)
    @OperationParam(aliases: ["name"])
    var symbol: String?

    /// The scope of the change: the working tree, or a commit or a range. Not
    /// with `file`.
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

    /// Calls `blastRadius(file:symbol:maxHops:)` for one file,
    /// `blastRadius(paths:maxHops:)` for a glob, or
    /// `blastRadius(scope:maxHops:)` for the working tree or a commit.
    ///
    /// `file` and `scope` are the `paths` and the `scope` of the endpoint,
    /// and the same rule reads them (`CodeContextGraphBlastRadiusTarget`): no
    /// `file` and no `scope`, both of them, and a `symbol` for more than one
    /// `file` that is a path, each give a corrective message, and the engine
    /// call does not run.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<BlastRadius> {
        let hops = maxHops ?? CodeContextDefaults.blastRadiusMaxHops
        return try await ToolSupport.outcome(after: parsedTarget()) { target in
            try await Self.run(target: target, maxHops: hops, on: context.operating)
        }
    }

    /// Reads `file`, `symbol` and `scope` as the files that change.
    ///
    /// - Returns: `.value(_:)` with the target, or `.corrective(_:)` when the
    ///   parameters do not name one set of changed files.
    private func parsedTarget() -> ChoiceParse<CodeContextGraphBlastRadiusTarget> {
        do {
            return .value(try .resolve(paths: file.map { path in [path] } ?? [], symbol: symbol, scope: scope))
        } catch {
            return .corrective(error.message)
        }
    }
}
