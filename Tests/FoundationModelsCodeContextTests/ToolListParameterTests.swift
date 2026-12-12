import Foundation
import FoundationModels
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the parameters that are lists on the `codeContext` endpoint (`paths`
/// of `get blastradius`, `languages` of `grep code`, `only` of
/// `get code_actions`): each takes a list, or one text as a list of one, in
/// each tool that hosts its operation, through `call(arguments:)` and
/// `perform(_:)`, and a value of another type gives the corrective of a
/// payload that does not decode.
struct ToolListParameterTests {
    // MARK: - Constants

    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Greeter.swift"

    /// The language of the fixture.
    private static let fixtureLanguage = "swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// The line of `helper()` in the fixture.
    private static let helperLine = 3

    /// The source of the fixture.
    private static let fixtureSource = """
        struct Greeter {}

        func helper() -> String {
            "hello"
        }
        """

    /// A kind of code action.
    private static let actionKind = "quickfix"

    /// The words that the text of a list parameter has for the model, so that
    /// it knows that it can send one text.
    private static let oneTextWords = "or one string"

    /// A value that is not a text and is not a list of texts, with its name.
    private static let wrongTypes: [(name: String, value: GeneratedContent)] = [
        ("number", 3.generatedContent),
        ("list of numbers", [1, 2].generatedContent),
        ("object", GeneratedContent(properties: ["a": "b"])),
        ("nested list", [["a"]].generatedContent),
        ("boolean", true.generatedContent),
    ]

    /// The operations that have a list parameter.
    enum ListOperation: CaseIterable, Sendable, CustomTestStringConvertible {
        case blastRadius
        case grepCode
        case codeActions

        /// The name for the report of a test.
        var testDescription: String { opString }

        /// The op string of the operation.
        var opString: String {
            switch self {
            case .blastRadius: GetBlastradiusOperation.opString
            case .grepCode: GrepCodeOperation.opString
            case .codeActions: GetCodeActionsOperation.opString
            }
        }

        /// The canonical name of the list parameter.
        var parameter: String {
            switch self {
            case .blastRadius: "paths"
            case .grepCode: "languages"
            case .codeActions: "only"
            }
        }

        /// The spellings of the list parameter: the name and its aliases.
        var spellings: [String] {
            switch self {
            case .blastRadius: ["paths", "file", "path", "filePath", "filename"]
            case .grepCode: ["languages", "extensions", "langs"]
            case .codeActions: ["only", "kinds", "actionKinds"]
            }
        }

        /// The one text that is the same as a list of it.
        var text: String {
            switch self {
            case .blastRadius: ToolListParameterTests.fixtureFile
            case .grepCode: ToolListParameterTests.fixtureLanguage
            case .codeActions: ToolListParameterTests.actionKind
            }
        }

        /// The op string of the mark set that has the operation.
        var markSet: String {
            switch self {
            case .blastRadius, .grepCode: ToolTest.searchMarkSet
            case .codeActions: ToolTest.navigationMarkSet
            }
        }

        /// The payload of a call of the operation.
        ///
        /// - Parameters:
        ///   - spelling: The spelling of the list parameter.
        ///   - value: The value of the list parameter.
        /// - Returns: The payload.
        func payload(spelling: String, value: GeneratedContent) -> GeneratedContent {
            switch self {
            case .blastRadius:
                return GeneratedContent(properties: ["op": opString, spelling: value])
            case .grepCode:
                return GeneratedContent(properties: ["op": opString, "pattern": "helper", spelling: value])
            case .codeActions:
                return GeneratedContent(properties: [
                    "op": opString, "file": ToolListParameterTests.fixtureFile,
                    "startLine": ToolListParameterTests.helperLine, "startCharacter": 1,
                    "endLine": ToolListParameterTests.helperLine, "endCharacter": 2, spelling: value,
                ])
            }
        }
    }

    // MARK: - Helpers

    /// Indexes the fixture, makes the fused tool of the mark set of
    /// `operation`, and gives it to `body`.
    private static func withTool(
        of operation: ListOperation,
        _ body: (OperationTool<CodeContextToolContext>) async throws -> Void
    ) async throws {
        try await ToolTest.withIndexedTool(
            source: fixtureSource, file: fixtureFile, embeddingDimension: embeddingDimension,
            make: ToolTest.fusing(markSet: operation.markSet)
        ) { tool, _ in try await body(tool) }
    }

    /// Encodes the schema of an operation as the model gets it.
    private static func encodedSchema(of operation: ListOperation) throws -> NSDictionary {
        switch operation {
        case .blastRadius: try TestJSON.encodedObject(GetBlastradiusOperation.generationSchema)
        case .grepCode: try TestJSON.encodedObject(GrepCodeOperation.generationSchema)
        case .codeActions: try TestJSON.encodedObject(GetCodeActionsOperation.generationSchema)
        }
    }

    /// Gives the metadata of the parameters of an operation, the one
    /// declaration of them.
    private static func metadata(of operation: ListOperation) -> [ParamMeta] {
        switch operation {
        case .blastRadius: GetBlastradiusOperation.parameterMetadata
        case .grepCode: GrepCodeOperation.parameterMetadata
        case .codeActions: GetCodeActionsOperation.parameterMetadata
        }
    }

    /// The text of the list parameter of an operation in its schema.
    private static func description(of operation: ListOperation) throws -> String {
        let schema = try encodedSchema(of: operation)
        let property = try #require(
            schema.value(forKeyPath: "properties.\(operation.parameter)") as? NSDictionary)
        return try #require(property["description"] as? String)
    }

    // MARK: - A text or a list, through perform

    @Test(arguments: ListOperation.allCases)
    func performTakesABareTextLikeAOneElementList(operation: ListOperation) async throws {
        try await Self.withTool(of: operation) { tool in
            let list = try await tool.perform(
                operation.payload(spelling: operation.parameter, value: [operation.text].generatedContent))
            for spelling in operation.spellings {
                let bare = try await tool.perform(
                    operation.payload(spelling: spelling, value: operation.text.generatedContent))

                #expect(bare == list, "spelling: \(spelling)")
            }
        }
    }

    @Test(arguments: ListOperation.allCases)
    func performTakesAListUnderEachSpelling(operation: ListOperation) async throws {
        try await Self.withTool(of: operation) { tool in
            let canonical = try await tool.perform(
                operation.payload(spelling: operation.parameter, value: [operation.text].generatedContent))
            for spelling in operation.spellings {
                let listed = try await tool.perform(
                    operation.payload(spelling: spelling, value: [operation.text].generatedContent))

                #expect(listed == canonical, "spelling: \(spelling)")
            }
        }
    }

    @Test(arguments: ListOperation.allCases)
    func performGivesTheCorrectiveOfADecodeForEachWrongType(operation: ListOperation) async throws {
        try await Self.withTool(of: operation) { tool in
            for wrong in Self.wrongTypes {
                for spelling in operation.spellings {
                    let payload = operation.payload(spelling: spelling, value: wrong.value)
                    await #expect(throws: OperationError.decodingFailed, "\(wrong.name) as \(spelling)") {
                        _ = try await tool.perform(payload)
                    }
                }
            }
        }
    }

    // MARK: - A text or a list, through call

    @Test(arguments: ListOperation.allCases)
    func callGivesTheSameAnswerForATextAndAListAndEachWrongType(operation: ListOperation) async throws {
        try await Self.withTool(of: operation) { tool in
            let list = try await tool.call(
                arguments: operation.payload(spelling: operation.parameter, value: [operation.text].generatedContent))
            var values = [operation.text.generatedContent] + Self.wrongTypes.map(\.value)
            values.append(GeneratedContent(kind: .null))
            for spelling in operation.spellings {
                for value in values {
                    let answer = try await tool.call(arguments: operation.payload(spelling: spelling, value: value))

                    #expect(answer == list, "spelling: \(spelling), value: \(value.jsonString)")
                }
            }
        }
    }

    @Test(arguments: ListOperation.allCases)
    func callRefusesTheOperationAsGraphQLOnly(operation: ListOperation) async throws {
        try await Self.withTool(of: operation) { tool in
            let answer = try await tool.call(
                arguments: operation.payload(spelling: operation.parameter, value: operation.text.generatedContent))

            #expect(answer.contains("GraphQL only"))
        }
    }

    // MARK: - The decoding of the operations

    @Test
    func blastRadiusDecodesATextAndAListAndNullAndAnEmptyList() throws {
        let text = try GetBlastradiusOperation(GeneratedContent(properties: ["paths": "a.swift"]))
        let list = try GetBlastradiusOperation(GeneratedContent(properties: ["paths": ["a.swift", "b.swift"]]))
        let null = try GetBlastradiusOperation(GeneratedContent(properties: ["paths": GeneratedContent(kind: .null)]))
        let empty = try GetBlastradiusOperation(GeneratedContent(properties: ["paths": [String]()]))
        let absent = try GetBlastradiusOperation(GeneratedContent(properties: [:]))

        #expect(text.paths == ["a.swift"])
        #expect(list.paths == ["a.swift", "b.swift"])
        #expect(null.paths == nil)
        #expect(empty.paths == [])
        #expect(absent.paths == nil)
    }

    @Test
    func grepCodeDecodesATextAndAListAndNullAndAnEmptyList() throws {
        func languages(_ value: GeneratedContent?) throws -> [String]? {
            try GrepCodeOperation(
                GeneratedContent(properties: ["pattern": "x", "languages": value ?? GeneratedContent(kind: .null)])
            ).languages
        }

        #expect(try languages("swift".generatedContent) == ["swift"])
        #expect(try languages(["swift", "rs"].generatedContent) == ["swift", "rs"])
        #expect(try languages(nil) == nil)
        #expect(try languages([String]().generatedContent) == [])
    }

    @Test
    func codeActionsDecodesATextAndAListAndNullAndAnEmptyList() throws {
        func only(_ value: GeneratedContent?) throws -> [String]? {
            try GetCodeActionsOperation(
                GeneratedContent(properties: [
                    "file": "a.swift", "startLine": 1, "startCharacter": 1, "endLine": 1, "endCharacter": 2,
                    "only": value ?? GeneratedContent(kind: .null),
                ])
            ).only
        }

        #expect(try only("quickfix".generatedContent) == ["quickfix"])
        #expect(try only(["quickfix", "refactor"].generatedContent) == ["quickfix", "refactor"])
        #expect(try only(nil) == nil)
        #expect(try only([String]().generatedContent) == [])
    }

    @Test
    func blastRadiusRoundTripsThroughItsContent() throws {
        let operation = GetBlastradiusOperation(paths: ["a", "b"], symbol: "s", scope: nil, maxHops: 2)

        let decoded = try GetBlastradiusOperation(operation.generatedContent)

        #expect(decoded.paths == ["a", "b"])
        #expect(decoded.symbol == "s")
        #expect(decoded.scope == nil)
        #expect(decoded.maxHops == 2)
    }

    @Test
    func grepCodeRoundTripsThroughItsContent() throws {
        let operation = GrepCodeOperation(pattern: "p", languages: ["swift"], filePattern: nil, maxResults: 3)

        let decoded = try GrepCodeOperation(operation.generatedContent)

        #expect(decoded.pattern == "p")
        #expect(decoded.languages == ["swift"])
        #expect(decoded.filePattern == nil)
        #expect(decoded.maxResults == 3)
    }

    @Test
    func codeActionsRoundTripsThroughItsContent() throws {
        let operation = GetCodeActionsOperation(
            file: "f", startLine: 1, startCharacter: 2, endLine: 3, endCharacter: 4, only: ["quickfix"])

        let decoded = try GetCodeActionsOperation(operation.generatedContent)

        #expect(decoded.file == "f")
        #expect(decoded.startLine == 1)
        #expect(decoded.startCharacter == 2)
        #expect(decoded.endLine == 3)
        #expect(decoded.endCharacter == 4)
        #expect(decoded.only == ["quickfix"])
    }

    // MARK: - ToolListParameter

    @Test
    func stringsReadsATextAsAListOfOne() throws {
        let content = GeneratedContent(properties: ["names": "a"])

        #expect(try ToolListParameter.strings(in: content, forProperty: "names") == ["a"])
    }

    @Test
    func stringsReadsAList() throws {
        let content = GeneratedContent(properties: ["names": ["a", "b"]])

        #expect(try ToolListParameter.strings(in: content, forProperty: "names") == ["a", "b"])
    }

    @Test
    func stringsReadsAnAbsentParameterAsNil() throws {
        let content = GeneratedContent(properties: ["other": "a"])

        #expect(try ToolListParameter.strings(in: content, forProperty: "names") == nil)
    }

    @Test
    func stringsReadsNullAsNil() throws {
        let content = GeneratedContent(properties: ["names": GeneratedContent(kind: .null)])

        #expect(try ToolListParameter.strings(in: content, forProperty: "names") == nil)
    }

    @Test
    func stringsReadsAnEmptyListAsAnEmptyList() throws {
        let content = GeneratedContent(properties: ["names": [String]()])

        #expect(try ToolListParameter.strings(in: content, forProperty: "names") == [])
    }

    @Test(arguments: ToolListParameterTests.wrongTypes.map(\.name))
    func stringsThrowsForAWrongType(name: String) throws {
        let wrong = try #require(Self.wrongTypes.first { $0.name == name })
        let content = GeneratedContent(properties: ["names": wrong.value])

        #expect(throws: (any Error).self) { try ToolListParameter.strings(in: content, forProperty: "names") }
    }

    @Test
    func contentKeepsAParameterThatHasAValueAndDropsOneThatHasNot() throws {
        let content = ToolListParameter.content(of: [("a", "x"), ("b", nil), ("c", 2)])

        guard case .structure(let properties, _) = content.kind else {
            Issue.record("the content is not a structure")
            return
        }
        #expect(properties.keys.sorted() == ["a", "c"])
    }

    @Test
    func theSchemaKeepsTheListTypeWhileABareTextDecodes() throws {
        let schema = try Self.encodedSchema(of: .blastRadius)
        let paths = try #require(schema.value(forKeyPath: "properties.paths") as? NSDictionary)

        #expect(paths["type"] as? String == "array")
        #expect(try GetBlastradiusOperation(GeneratedContent(properties: ["paths": "a"])).paths == ["a"])
    }

    // MARK: - The schema and the declaration

    @Test(arguments: ListOperation.allCases)
    func theSchemaHasTheParametersInTheOrderOfTheDeclaration(operation: ListOperation) throws {
        let schema = try Self.encodedSchema(of: operation)

        #expect(schema["x-order"] as? [String] == Self.metadata(of: operation).map(\.name))
    }

    @Test(arguments: ListOperation.allCases)
    func theSchemaRequiresTheParametersThatTheDeclarationRequires(operation: ListOperation) throws {
        let schema = try Self.encodedSchema(of: operation)
        let required = Set(schema["required"] as? [String] ?? [])

        #expect(required == Set(Self.metadata(of: operation).filter(\.required).map(\.name)))
    }

    @Test(arguments: ListOperation.allCases)
    func theSchemaHasTheTextsOfTheDeclaration(operation: ListOperation) throws {
        let schema = try Self.encodedSchema(of: operation)
        let properties = try #require(schema["properties"] as? NSDictionary)
        let described = Self.metadata(of: operation).map { parameter in
            (properties[parameter.name] as? NSDictionary)?["description"] as? String
        }

        #expect(described == Self.metadata(of: operation).map { Optional($0.description) })
    }

    @Test(arguments: ListOperation.allCases)
    func theSchemaHasTheTypesOfTheDeclaration(operation: ListOperation) throws {
        let schema = try Self.encodedSchema(of: operation)
        let properties = try #require(schema["properties"] as? NSDictionary)
        let types = Self.metadata(of: operation).map { parameter in
            (properties[parameter.name] as? NSDictionary)?["type"] as? String
        }

        #expect(types == Self.metadata(of: operation).map { Optional(Self.jsonType(of: $0.type)) })
    }

    /// The JSON schema type that a parameter type has.
    private static func jsonType(of type: ParamType) -> String {
        switch type {
        case .string: "string"
        case .integer: "integer"
        case .number: "number"
        case .boolean: "boolean"
        case .object: "object"
        case .array: "array"
        }
    }

    // MARK: - The text for the model

    @Test(arguments: ListOperation.allCases)
    func theTextOfTheSchemaOfAnOperationSaysThatOneTextIsEnough(operation: ListOperation) throws {
        #expect(try Self.description(of: operation).contains(Self.oneTextWords))
    }

    /// The operations here are GraphQL only, so the fused schema of the model
    /// view does not have them: the descriptors of the tool carry their
    /// parameters, as the host and the catalog read them.
    @Test(arguments: ListOperation.allCases)
    func theTextOfTheDescriptorOfTheToolSaysThatOneTextIsEnough(operation: ListOperation) async throws {
        try await Self.withTool(of: operation) { tool in
            let descriptor = try #require(tool.operationDescriptors.first { $0.opString == operation.opString })
            let parameter = try #require(descriptor.parameters.first { $0.name == operation.parameter })

            #expect(parameter.description.contains(Self.oneTextWords))
        }
    }
}
