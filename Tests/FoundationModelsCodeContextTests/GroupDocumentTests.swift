import Testing

@testable import FoundationModelsCodeContext

/// Proves that ``GroupDocument`` makes the endpoint document of a group
/// document from the source text of the group document.
struct GroupDocumentTests {
    /// A group document whose field has arguments and a selection.
    private static let groupText = #"{ code { found: search(query: "Greeter", kind: "class") { name kind } } }"#

    /// The endpoint document of ``groupText``: the root field of `search`
    /// under the response key, with the arguments and the selection as the
    /// group document writes them.
    private static let endpointText = #"{ found: searchSymbols(query: "Greeter", kind: "class") { name kind } }"#

    /// The endpoint document keeps the source text of the arguments and the
    /// selection of each group field.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theEndpointDocumentKeepsTheSourceTextOfTheField() async throws {
        try await CodeContextGraphTests.withGraph { graph, _ in
            let document = try GroupDocument(text: Self.groupText, group: graph.catalogGroup)

            #expect(document.endpointText == Self.endpointText)
        }
    }
}
