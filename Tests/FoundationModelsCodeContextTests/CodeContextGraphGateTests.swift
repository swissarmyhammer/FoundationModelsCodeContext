import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the gate of the direct doors of the `codeContext` endpoint:
/// `execute` and `subscribe` run `GraphQLGate.check` with the unknown-caller
/// rule before they run a document, so a host that calls the endpoint
/// directly does not go around the gate of the composed endpoint.
///
/// Each test runs a mutation on an endpoint over ``MutationSpyOperating``,
/// whose count of the calls of the operation of each mutation tells if the
/// mutation ran, and whose count of calls tells if any resolver ran. A known
/// caller, a model run and a child run included, runs each mutation, as before
/// 2026-12-09 (D100 (a)). A denial of the gate is final at the door: for each
/// code, the door gives the response of the gate and passes no denied document
/// on to the engine; each denied document selects `stopLanguageServers`. A
/// document in which a name selects no one definition is one of them: the
/// engine can end the process on it (GraphQL 4.4.0 `validate` on one
/// operation written two times).
struct CodeContextGraphGateTests {
    // MARK: - Constants

    /// The field of a server that the mutation of each test selects.
    private static let realFieldName = "command"

    /// A wrong name of ``realFieldName``, in the document of
    /// ``DeniedDocument/wrongFieldName``.
    private static let wrongFieldName = "commnd"

    /// The mutation of each test.
    private static let stopDocument = "mutation { stopLanguageServers { \(realFieldName) } }"

    /// A mutation that gives no `layer` to `rebuildIndex`, thus it relies
    /// on the default of the schema.
    private static let defaultedDocument = "mutation { rebuildIndex(input: {}) { filesWalked } }"

    /// The name of the operations and of the fragment of the documents that
    /// give one name two times.
    private static let repeatedName = "A"

    /// The times that a document writes its one operation.
    private static let repetitions = 3

    // MARK: - The endpoints of a host

    /// An endpoint of the package that a host builds its gate from.
    enum HostEndpoint: CaseIterable {
        /// The endpoint over the operations of a code context.
        case live

        /// The endpoint of the schema-only group, with no context.
        case schemaOnly
    }

    // MARK: - Origins

    /// A caller of the direct door whose origin the gate knows.
    enum KnownOrigin: String, CaseIterable, CustomTestStringConvertible {
        /// A person: the call has a viewer.
        case person

        /// A root model run: the call has a `ToolContext` with no parent
        /// session.
        case rootModelRun

        /// A child agent run: the call has a `ToolContext` with a parent
        /// session.
        case childRun

        /// The name of the origin in the test report.
        var testDescription: String {
            rawValue
        }
    }

    // MARK: - Mutations

    /// A mutation of the endpoint, with the count of the fake that tells if
    /// it ran.
    enum Mutation: String, CaseIterable, CustomTestStringConvertible {
        /// `startLanguageServers`.
        case startLanguageServers

        /// `stopLanguageServers`.
        case stopLanguageServers

        /// `rebuildIndex`.
        case rebuildIndex

        /// The document of the mutation.
        var document: String {
            switch self {
            case .startLanguageServers:
                "mutation { startLanguageServers { \(CodeContextGraphGateTests.realFieldName) } }"
            case .stopLanguageServers:
                CodeContextGraphGateTests.stopDocument
            case .rebuildIndex:
                "mutation { rebuildIndex(input: { layer: ALL }) { filesWalked } }"
            }
        }

        /// The count of the calls of the operation of the mutation.
        var calls: KeyPath<MutationSpyOperating, Counter> {
            switch self {
            case .startLanguageServers:
                \.starts
            case .stopLanguageServers:
                \.stops
            case .rebuildIndex:
                \.rebuilds
            }
        }

        /// The name of the mutation in the test report.
        var testDescription: String {
            rawValue
        }
    }

    // MARK: - execute

    /// A known caller runs each mutation through `execute`: its operation is
    /// called one time. A root model run and a child run are known callers:
    /// the mark of each mutation states that a model and a child run can run
    /// it.
    @Test(
        .timeLimit(.minutes(testTimeLimitMinutes)), arguments: KnownOrigin.allCases, Mutation.allCases)
    func aKnownCallerRunsTheMutation(origin: KnownOrigin, mutation: Mutation) async throws {
        let spy = MutationSpyOperating()
        let graph = try Self.graph(over: spy)

        _ = try await Self.run(mutation.document, on: graph, from: origin)

        #expect(await spy[keyPath: mutation.calls].value == 1)
    }

    // MARK: - Denied documents

    /// A document that the gate of the direct doors denies: the denial is
    /// final at the door, so no resolver runs, and the response is the one of
    /// the gate, never an error of the engine.
    enum DeniedDocument: String, CaseIterable, CustomTestStringConvertible {
        /// A document that does not parse, sent by a person.
        case unparsed

        /// A document with a wrong field name, sent by a person.
        case wrongFieldName

        /// The mutation, sent by an unknown caller: no viewer, no
        /// `ToolContext`, not a child run.
        case unknownCaller

        /// One mutation with no name, written several times, sent by a
        /// person.
        case repeatedOperation

        /// One mutation with a name, written several times, sent by a person.
        case repeatedNamedOperation

        /// Two mutations of one name, sent by a person.
        case duplicateOperationName

        /// Two fragments of one name, sent by a person.
        case duplicateFragmentName

        /// The document.
        var document: String {
            switch self {
            case .unparsed:
                "mutation { stopLanguageServers { \(CodeContextGraphGateTests.realFieldName) }"
            case .wrongFieldName:
                "mutation { stopLanguageServers { \(CodeContextGraphGateTests.wrongFieldName) } }"
            case .unknownCaller:
                CodeContextGraphGateTests.stopDocument
            case .repeatedOperation:
                Self.repeated(CodeContextGraphGateTests.stopDocument)
            case .repeatedNamedOperation:
                Self.repeated(Self.namedMutation(of: "stopLanguageServers"))
            case .duplicateOperationName:
                Self.namedMutation(of: "stopLanguageServers") + " "
                    + Self.namedMutation(of: "startLanguageServers")
            case .duplicateFragmentName:
                "mutation { ...\(CodeContextGraphGateTests.repeatedName) } "
                    + Self.fragment(of: "stopLanguageServers") + " " + Self.fragment(of: "startLanguageServers")
            }
        }

        /// The operation that the call names, or `nil`.
        var operationName: String? {
            switch self {
            case .repeatedNamedOperation, .duplicateOperationName:
                CodeContextGraphGateTests.repeatedName
            case .unparsed, .wrongFieldName, .unknownCaller, .repeatedOperation, .duplicateFragmentName:
                nil
            }
        }

        /// The refusal of the document by its definitions, or `nil` for a
        /// document that the gate denies for another cause.
        var refusal: GraphQLDocumentRefusal? {
            switch self {
            case .repeatedOperation:
                .anonymousOperationNotAlone
            case .repeatedNamedOperation, .duplicateOperationName:
                .duplicateOperationName(CodeContextGraphGateTests.repeatedName)
            case .duplicateFragmentName:
                .duplicateFragmentName(CodeContextGraphGateTests.repeatedName)
            case .unparsed, .wrongFieldName, .unknownCaller:
                nil
            }
        }

        /// The viewer of the call: a person, so that the unknown-caller rule
        /// is not the denial of a bad document, or `nil` for the unknown
        /// caller.
        var viewer: GraphQLViewer? {
            switch self {
            case .unparsed, .wrongFieldName, .repeatedOperation, .repeatedNamedOperation, .duplicateOperationName,
                .duplicateFragmentName:
                CodeContextGraphTests.person
            case .unknownCaller:
                nil
            }
        }

        /// The code of the denial.
        var code: String {
            switch self {
            case .unparsed:
                GraphQLToolkitError.graphQLParseFailed(detail: "").code
            case .wrongFieldName, .repeatedOperation, .repeatedNamedOperation, .duplicateOperationName,
                .duplicateFragmentName:
                GraphQLToolkitError.graphQLValidationFailed(detail: "").code
            case .unknownCaller:
                GraphQLFieldDenial.unknownCallerCode
            }
        }

        /// The name of the document in the test report.
        var testDescription: String {
            rawValue
        }

        /// Writes one operation ``CodeContextGraphGateTests/repetitions``
        /// times.
        private static func repeated(_ operation: String) -> String {
            Array(repeating: operation, count: CodeContextGraphGateTests.repetitions).joined(separator: " ")
        }

        /// Gives a mutation with the repeated name that selects one field.
        private static func namedMutation(of field: String) -> String {
            "mutation \(CodeContextGraphGateTests.repeatedName) "
                + "{ \(field) { \(CodeContextGraphGateTests.realFieldName) } }"
        }

        /// Gives a fragment with the repeated name that selects one field.
        private static func fragment(of field: String) -> String {
            "fragment \(CodeContextGraphGateTests.repeatedName) on Mutation "
                + "{ \(field) { \(CodeContextGraphGateTests.realFieldName) } }"
        }
    }

    /// A denied document reaches no resolver through `execute`: no operation
    /// of the fake is called.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: DeniedDocument.allCases)
    func aDeniedDocumentReachesNoResolver(denied: DeniedDocument) async throws {
        let spy = MutationSpyOperating()
        let graph = try Self.graph(over: spy)

        _ = try await Self.execute(denied, on: graph)

        #expect(await spy.calls.value == 0)
    }

    /// `execute` gives the code of the denial of the gate.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: DeniedDocument.allCases)
    func executeGivesTheCodeOfTheDenial(denied: DeniedDocument) async throws {
        let graph = try Self.graph(over: MutationSpyOperating())

        let response = try await Self.execute(denied, on: graph)

        #expect(try CodeContextGraphTests.codes(of: response) == [denied.code])
    }

    /// `execute` gives the response of the gate itself, never the error of
    /// the engine for the same document.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: DeniedDocument.allCases)
    func executeGivesTheResponseOfTheGate(denied: DeniedDocument) async throws {
        let graph = try Self.graph(over: MutationSpyOperating())

        let response = try await Self.execute(denied, on: graph)

        #expect(response == (try await Self.gateResponse(of: denied, on: graph)))
    }

    /// The denial of a wrong field name corrects it: its
    /// `extensions.correction` names the real field.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func theDenialOfAWrongFieldNameNamesTheRealField() async throws {
        let graph = try Self.graph(over: MutationSpyOperating())

        let response = try await Self.execute(.wrongFieldName, on: graph)

        #expect(try CodeContextGraphTests.corrections(of: response).first?.contains("\"\(Self.realFieldName)\"") == true)
    }

    /// The denial of a document in which a name selects no one definition
    /// has the correction of its refusal.
    @Test(
        .timeLimit(.minutes(testTimeLimitMinutes)),
        arguments: DeniedDocument.allCases.filter { denied in denied.refusal != nil })
    func theDenialOfARepeatedDefinitionSaysWhatIsRepeated(denied: DeniedDocument) async throws {
        let graph = try Self.graph(over: MutationSpyOperating())

        let response = try await Self.execute(denied, on: graph)

        #expect(try CodeContextGraphTests.corrections(of: response) == [denied.refusal?.correction])
    }

    // MARK: - subscribe

    /// A denied document reaches no resolver through `subscribe`. A feed
    /// changes nothing, so the unknown-caller rule lets a subscription pass;
    /// a mutation document sent to this door is the call that the gate
    /// refuses.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: DeniedDocument.allCases)
    func aDeniedDocumentReachesNoResolverThroughSubscribe(denied: DeniedDocument) async throws {
        let spy = MutationSpyOperating()
        let graph = try Self.graph(over: spy)

        _ = try await Self.firstSubscribeResponse(of: denied, on: graph)

        #expect(await spy.calls.value == 0)
    }

    /// The first response of `subscribe` is the response of the gate itself.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: DeniedDocument.allCases)
    func subscribeGivesTheResponseOfTheGate(denied: DeniedDocument) async throws {
        let graph = try Self.graph(over: MutationSpyOperating())

        let response = try await Self.firstSubscribeResponse(of: denied, on: graph)

        #expect(response == (try await Self.gateResponse(of: denied, on: graph)))
    }

    /// The stream of a denial of `subscribe` ends after its one response.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: DeniedDocument.allCases)
    func theStreamOfADenialEndsAfterOneResponse(denied: DeniedDocument) async throws {
        let graph = try Self.graph(over: MutationSpyOperating())
        let stream = try await Self.subscribeStream(of: denied, on: graph)

        var responses = 0
        for try await _ in stream {
            responses += 1
        }

        #expect(responses == 1)
    }

    // MARK: - The schema of the gate

    /// The endpoint gives the schema that runs its documents, thus a gate in
    /// front of it checks a call against what the resolvers get.
    @Test
    func theEndpointGivesTheSchemaThatRunsItsDocuments() throws {
        let graph = try Self.graph(over: MutationSpyOperating())

        #expect(graph.executableSchema === graph.api.schema.schema)
    }

    /// A call that relies on a default of the schema passes the gate of the
    /// direct door: its mutation runs.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aCallThatReliesOnASchemaDefaultRuns() async throws {
        let spy = MutationSpyOperating()
        let graph = try Self.graph(over: spy)

        _ = try await CodeContextGraphTests.run(
            Self.defaultedDocument, on: graph, as: CodeContextGraphTests.person)

        #expect(await spy.rebuilds.value == 1)
    }

    /// A call that leaves out an optional input field with a default of the
    /// schema passes the gate that a host builds from the endpoint, the
    /// schema-only one and the live one.
    @Test(.timeLimit(.minutes(testTimeLimitMinutes)), arguments: HostEndpoint.allCases)
    func aCallThatReliesOnASchemaDefaultPassesTheGateOfAHost(hostEndpoint: HostEndpoint) async throws {
        let endpoint: any GraphQLEndpoint =
            switch hostEndpoint {
            case .live: try Self.graph(over: MutationSpyOperating())
            case .schemaOnly: try CodeContextGraph.schemaOnlyGroup().endpoint(nil)
            }

        let denial = await GraphQLGate.check(
            query: Self.defaultedDocument, variables: [:], operationName: nil, endpoint: endpoint,
            schema: GraphQLGateSchema(endpoint: endpoint), viewer: CodeContextGraphTests.person, checks: [],
            isChildRun: false, refusesUnknownCaller: true, nameHints: endpoint.nameHints)

        #expect(denial == nil)
    }

    // MARK: - Helpers

    /// Makes the endpoint over a fake.
    ///
    /// - Parameter operating: The fake that each field calls.
    /// - Returns: The endpoint.
    /// - Throws: An error of the schema builder.
    private static func graph(over operating: MutationSpyOperating) throws -> CodeContextGraph {
        try CodeContextGraph(
            operating: operating, rootDirectory: FileManager.default.temporaryDirectory, changeLog: IndexChangeLog())
    }

    /// Runs a denied document through `execute`, from its caller.
    ///
    /// - Parameters:
    ///   - denied: The denied document.
    ///   - graph: The endpoint.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint.
    private static func execute(_ denied: DeniedDocument, on graph: CodeContextGraph) async throws -> String {
        try await graph.execute(
            query: denied.document, variables: [:], operationName: denied.operationName, viewer: denied.viewer)
    }

    /// Gives the response of the gate itself for a denied document: the
    /// denial of `GraphQLGate.check` as the direct doors run it, as JSON. The
    /// call is not a child run: a person or an unknown caller sends each
    /// denied document, out of any `ToolContext`.
    ///
    /// - Parameters:
    ///   - denied: The denied document.
    ///   - graph: The endpoint.
    /// - Returns: The JSON text of the denial.
    /// - Throws: A failure of `#require` when the gate does not deny the
    ///   document, or an error of the JSON encoder.
    private static func gateResponse(of denied: DeniedDocument, on graph: CodeContextGraph) async throws -> String {
        let denial = await GraphQLGate.check(
            query: denied.document, variables: [:], operationName: denied.operationName, endpoint: graph,
            schema: graph.gateSchema,
            viewer: denied.viewer, checks: [], isChildRun: false, refusesUnknownCaller: true,
            nameHints: CodeContextGraph.nameHints)
        return try #require(denial).responseJSON()
    }

    /// Sends a denied document to `subscribe`, from its caller.
    ///
    /// - Parameters:
    ///   - denied: The denied document.
    ///   - graph: The endpoint.
    /// - Returns: The stream of JSON responses.
    /// - Throws: A fault of the endpoint.
    private static func subscribeStream(
        of denied: DeniedDocument, on graph: CodeContextGraph
    ) async throws -> AsyncThrowingStream<String, Error> {
        try await graph.subscribe(
            query: denied.document, variables: [:], operationName: denied.operationName, viewer: denied.viewer)
    }

    /// Gives the first response of a denied document that its caller sends
    /// to `subscribe`.
    ///
    /// - Parameters:
    ///   - denied: The denied document.
    ///   - graph: The endpoint.
    /// - Returns: The JSON text of the first response.
    /// - Throws: A fault of the endpoint, or a failure of `#require` when the
    ///   stream ends with no response.
    private static func firstSubscribeResponse(
        of denied: DeniedDocument, on graph: CodeContextGraph
    ) async throws -> String {
        let stream = try await subscribeStream(of: denied, on: graph)
        var iterator = stream.makeAsyncIterator()
        return try #require(try await iterator.next())
    }

    /// Runs one document from a known origin.
    ///
    /// - Parameters:
    ///   - document: The document.
    ///   - graph: The endpoint.
    ///   - origin: The caller.
    /// - Returns: The JSON text of the response.
    /// - Throws: A fault of the endpoint, or of the child run.
    private static func run(
        _ document: String, on graph: CodeContextGraph, from origin: KnownOrigin
    ) async throws -> String {
        switch origin {
        case .person:
            return try await CodeContextGraphTests.run(document, on: graph, as: CodeContextGraphTests.person)
        case .rootModelRun:
            return try await CodeContextGraphTests.runAsModelRun(document, on: graph)
        case .childRun:
            return try await CodeContextGraphTests.run(document, on: graph, in: try await RunContexts.childRun())
        }
    }
}
