import FoundationModels
import Operations

/// The `get callgraph` operation, a field of the group `code`.
///
/// It walks the call graph from one symbol: to its callers, to its callees, or
/// in the two directions.
@Generable
@Operation(
    verb: "get",
    noun: "callgraph",
    description: "Walk the call graph from one symbol: to the callers, to the callees, or in the two directions.",
    isReadOnly: true,
    exposure: .graphQL
)
internal struct GetCallgraphOperation {
    /// The symbol where the walk starts.
    @Guide(description: ParameterGuide.graphSymbol)
    @OperationParam(aliases: ["name", "locator"])
    var symbol: String

    /// The direction of the walk, or `nil` for the default.
    @Guide(
        description: "The direction of the walk: inbound (to the callers), outbound (to the callees) or both.",
        .anyOf(["inbound", "outbound", "both"])
    )
    @OperationParam(aliases: ["dir"])
    var direction: String?

    /// The maximum number of levels of the walk, or `nil` for the default.
    @Guide(description: "The maximum number of call levels to walk.")
    @OperationParam(aliases: ["depth"])
    var maxDepth: Int?
}

extension GetCallgraphOperation {
    /// The allowed names of `direction`, and the walk direction of each name.
    static let directionChoices = ToolSupport.choiceTable(for: CallGraphDirection.self)

    /// Calls `callGraph(of:direction:maxDepth:)`.
    ///
    /// The model gives a locator from 1; `ToolCoordinates` converts it to the
    /// 0-based locator of the engine, and reads its file as the endpoint reads
    /// each path: a file that is not in the session folder gives
    /// `INVALID_PATH`.
    ///
    /// - Parameter context: The tool context.
    /// - Returns: The engine result, or a corrective message.
    /// - Throws: An error that the model cannot correct.
    func execute(in context: CodeContextToolContext) async throws -> ToolOutcome<CallGraph> {
        let parse = ToolSupport.parseOptionalChoice(direction, choices: Self.directionChoices, parameter: "direction")
        return try await ToolSupport.outcome(after: parse) { walkDirection in
            try await context.operating.callGraph(
                of: ToolCoordinates.zeroBased(locator: symbol, in: context.root),
                direction: walkDirection ?? CodeContextDefaults.callGraphDirection,
                maxDepth: maxDepth ?? CodeContextDefaults.callGraphMaxDepth
            )
        }
    }
}
