import Foundation
import FoundationModels
import Operations
import Testing

@testable import FoundationModelsCodeContext

/// Tests the ten operations of the `code_navigation` tool.
///
/// Each test indexes a small Swift fixture and calls the tool as the model
/// calls it: with a `GeneratedContent` payload. The fixture has no project
/// marker, so no LSP daemon starts. Each operation then falls back to the LSP
/// index, and the `sourceLayer` of each result is `lspIndex`.
///
/// The engine counts lines and columns from 0, and the tool from 1. Thus each
/// direct engine call uses the 0-based constants, and each tool call uses the
/// 1-based `tool` constants of the same position.
struct CodeNavigationToolTests {
    /// The file of the fixture, relative to the workspace root.
    private static let fixtureFile = "Greeter.swift"

    /// The dimension of the fake embedding vectors.
    private static let embeddingDimension = 8

    /// A fixture with two symbols: `Greeter.greet()` calls the free function
    /// `helper()`.
    private static let fixtureSource = """
        struct Greeter {
            func greet() -> String {
                return helper()
            }
        }

        func helper() -> String {
            "hello"
        }
        """

    /// The 0-based line of the free function `helper` of the fixture, for a
    /// direct engine call.
    private static let helperLine = 6

    /// A 0-based character offset inside the name `helper` on `helperLine`,
    /// for a direct engine call.
    private static let helperCharacter = 5

    /// The 0-based character offset that follows the name `helper` on
    /// `helperLine`. The range of `get code_actions` ends here.
    private static let helperEndCharacter = 11

    /// `helperLine` as the tool takes it: from 1.
    private static let toolLine = helperLine + 1

    /// `helperCharacter` as the tool takes it: from 1.
    private static let toolCharacter = helperCharacter + 1

    /// `helperEndCharacter` as the tool takes it: from 1.
    private static let toolEndCharacter = helperEndCharacter + 1

    /// The maximum number of results of the calls that give a maximum.
    private static let callMaxResults = 5

    /// The new name that `get rename_edits` gives to `helper`.
    private static let newHelperName = "greeting"

    /// The query of `search workspace_symbol`.
    private static let symbolQuery = "helper"

    /// A commit name that no repository holds.
    private static let badSha = "0000000000000000000000000000000000000000"

    /// The op strings of the ten operations, in the order of the fused schema.
    private static let operationStrings = [
        "get definition", "get type_definition", "get hover", "get references", "get implementations",
        "get code_actions", "get rename_edits", "get inbound_calls", "search workspace_symbol", "get diagnostics",
    ]

    /// Indexes the fixture, makes the tool, and gives the tool and the
    /// `CodeContext` to `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error that the setup or `body` throws.
    private static func withIndexedTool(
        _ body: (OperationTool<CodeContextToolContext>, CodeContext<FakeLanguageServerConnection>) async throws -> Void
    ) async throws {
        try await ToolTest.withIndexedTool(
            source: fixtureSource,
            file: fixtureFile,
            embeddingDimension: embeddingDimension,
            make: { try CodeNavigationTool.make(context: $0) },
            body
        )
    }

    // MARK: - The tool

    @Test
    func toolExposesTenOperations() async throws {
        try await Self.withIndexedTool { tool, _ in
            #expect(tool.name == "code_navigation")
            #expect(tool.operations.map(\.opString) == Self.operationStrings)
        }
    }

    // MARK: - The operations

    @Test
    func eachOperationReturnsTheJSONOfTheEngineResult() async throws {
        try await Self.withIndexedTool { tool, context in
            let definition = try await context.definition(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter, includeSource: true
            )
            let typeDefinition = try await context.typeDefinition(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter, includeSource: true
            )
            let hover = try await context.hover(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
            )
            let references = try await context.references(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter,
                includeDeclaration: true, maxResults: Self.callMaxResults
            )
            let implementations = try await context.implementations(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter,
                includeSource: true, maxResults: Self.callMaxResults
            )

            #expect(definition.sourceLayer == .lspIndex)
            #expect(typeDefinition.sourceLayer == .lspIndex)
            #expect(hover.sourceLayer == .lspIndex)
            #expect(references.sourceLayer == .lspIndex)
            #expect(implementations.sourceLayer == .lspIndex)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get definition", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter, "includeSource": true,
                        ]),
                        try TestJSON.encodedText(definition)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get type_definition", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter, "includeSource": true,
                        ]),
                        try TestJSON.encodedText(typeDefinition)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get hover", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        try TestJSON.encodedText(hover)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get references", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter, "includeDeclaration": true,
                            "maxResults": Self.callMaxResults,
                        ]),
                        try TestJSON.encodedText(references)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get implementations", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter, "includeSource": true,
                            "maxResults": Self.callMaxResults,
                        ]),
                        try TestJSON.encodedText(implementations)
                    ),
                ],
                on: tool
            )
        }
    }

    @Test
    func defaultsMatchTheDirectEngineCall() async throws {
        try await Self.withIndexedTool { tool, context in
            let definition = try await context.definition(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
            )
            let references = try await context.references(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
            )
            let implementations = try await context.implementations(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
            )

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get definition", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        try TestJSON.encodedText(definition)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get references", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        try TestJSON.encodedText(references)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get implementations", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        try TestJSON.encodedText(implementations)
                    ),
                ],
                on: tool
            )
        }
    }

    // MARK: - The aliases

    @Test
    func aliasesDispatchToTheCanonicalOperation() async throws {
        try await Self.withIndexedTool { tool, context in
            let definition = try TestJSON.encodedText(
                try await context.definition(
                    filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
                )
            )
            let typeDefinition = try TestJSON.encodedText(
                try await context.typeDefinition(
                    filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
                )
            )
            let hover = try TestJSON.encodedText(
                try await context.hover(
                    filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
                )
            )
            let references = try TestJSON.encodedText(
                try await context.references(
                    filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
                )
            )

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get typedefinition", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        typeDefinition
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "type_definition get", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        typeDefinition
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "goto def", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        definition
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "find references", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        references
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "find reference", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        references
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get refs", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        references
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get hover", "path": Self.fixtureFile, "row": Self.toolLine,
                            "column": Self.toolCharacter,
                        ]),
                        hover
                    ),
                ],
                on: tool
            )
        }
    }

    // MARK: - The corrective output

    /// A host call with no `line` is refused with the missing parameter
    /// `line`: `get hover` is GraphQL only, so the host path runs it, and that
    /// path throws the refusal.
    @Test
    func aMissingLineIsRefusedWithTheMissingParameter() async throws {
        try await Self.withIndexedTool { tool, _ in
            await #expect {
                try await tool.perform(
                    GeneratedContent(properties: [
                        "op": "get hover", "file": Self.fixtureFile, "character": Self.toolCharacter,
                    ])
                )
            } throws: { error in
                guard case OperationError.missingRequired(let parameters) = error else { return false }
                return parameters == ["line"]
            }
        }
    }

    // MARK: - The edit, call and diagnostics operations

    @Test
    func eachNewOperationReturnsTheJSONOfTheEngineResult() async throws {
        try await Self.withIndexedTool { tool, context in
            let codeActions = try await context.codeActions(
                filePath: Self.fixtureFile, startLine: Self.helperLine, startCharacter: Self.helperCharacter,
                endLine: Self.helperLine, endCharacter: Self.helperEndCharacter
            )
            let renameEdits = try await context.renameEdits(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter,
                newName: Self.newHelperName
            )
            let inboundCalls = try await context.inboundCalls(
                filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
            )
            let workspaceSymbols = try await context.workspaceSymbols(query: Self.symbolQuery)

            #expect(renameEdits.canRename == false)
            #expect(workspaceSymbols.symbols.isEmpty)

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get code_actions", "file": Self.fixtureFile, "startLine": Self.toolLine,
                            "startCharacter": Self.toolCharacter, "endLine": Self.toolLine,
                            "endCharacter": Self.toolEndCharacter,
                        ]),
                        try TestJSON.encodedText(codeActions)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get rename_edits", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter, "newName": Self.newHelperName,
                        ]),
                        try TestJSON.encodedText(renameEdits)
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get inbound_calls", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        try TestJSON.encodedText(inboundCalls)
                    ),
                    (
                        GeneratedContent(properties: ["op": "search workspace_symbol", "query": Self.symbolQuery]),
                        try TestJSON.encodedText(workspaceSymbols)
                    ),
                ],
                on: tool
            )
        }
    }

    @Test
    func diagnosticsWithTheFileScopeGivesTheReport() async throws {
        try await Self.withIndexedTool { tool, context in
            let report = try TestJSON.encodedText(try await context.diagnostics(scope: .file(Self.fixtureFile)))

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get diagnostics", "scope": "file", "file": Self.fixtureFile,
                        ]),
                        report
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get diagnostics", "scope": "file", "path": Self.fixtureFile,
                        ]),
                        report
                    ),
                ],
                on: tool
            )
        }
    }

    // MARK: - The aliases of the new operations

    @Test
    func newOperationAliasesDispatch() async throws {
        try await Self.withIndexedTool { tool, context in
            let codeActions = try TestJSON.encodedText(
                try await context.codeActions(
                    filePath: Self.fixtureFile, startLine: Self.helperLine, startCharacter: Self.helperCharacter,
                    endLine: Self.helperLine, endCharacter: Self.helperEndCharacter
                )
            )
            let renameEdits = try TestJSON.encodedText(
                try await context.renameEdits(
                    filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter,
                    newName: Self.newHelperName
                )
            )
            let inboundCalls = try TestJSON.encodedText(
                try await context.inboundCalls(
                    filePath: Self.fixtureFile, line: Self.helperLine, character: Self.helperCharacter
                )
            )
            let workspaceSymbols = try TestJSON.encodedText(try await context.workspaceSymbols(query: Self.symbolQuery))
            let report = try TestJSON.encodedText(try await context.diagnostics(scope: .file(Self.fixtureFile)))

            try await ToolTest.expectEachCall(
                [
                    (
                        GeneratedContent(properties: [
                            "op": "get codeactions", "file": Self.fixtureFile, "startLine": Self.toolLine,
                            "startCharacter": Self.toolCharacter, "endLine": Self.toolLine,
                            "endCharacter": Self.toolEndCharacter,
                        ]),
                        codeActions
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get code_action", "file": Self.fixtureFile, "startLine": Self.toolLine,
                            "startCharacter": Self.toolCharacter, "endLine": Self.toolLine,
                            "endCharacter": Self.toolEndCharacter,
                        ]),
                        codeActions
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get rename_edits", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter, "name": Self.newHelperName,
                        ]),
                        renameEdits
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get inboundcalls", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        inboundCalls
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get callers", "file": Self.fixtureFile, "line": Self.toolLine,
                            "character": Self.toolCharacter,
                        ]),
                        inboundCalls
                    ),
                    (
                        GeneratedContent(properties: ["op": "search symbols", "query": Self.symbolQuery]),
                        workspaceSymbols
                    ),
                    (
                        GeneratedContent(properties: [
                            "op": "get errors", "scope": "file", "file": Self.fixtureFile,
                        ]),
                        report
                    ),
                ],
                on: tool
            )
        }
    }

    // MARK: - The corrective output of `get diagnostics`

    @Test
    func theDiagnosticsScopeAndSeverityGiveTheCorrectiveOutput() async throws {
        try await Self.withIndexedTool { tool, _ in
            let missingFile = try await tool.perform(
                GeneratedContent(properties: ["op": "get diagnostics", "scope": "file"])
            )
            let missingSha = try await tool.perform(
                GeneratedContent(properties: ["op": "get diagnostics", "scope": "sha"])
            )
            let unknownScope = try await tool.perform(
                GeneratedContent(properties: ["op": "get diagnostics", "scope": "bogus"])
            )
            let unknownSeverity = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get diagnostics", "scope": "file", "file": Self.fixtureFile, "severity": "loud",
                ])
            )

            #expect(
                try ToolTest.decodedString(missingFile)
                    .hasPrefix("Give the parameter `file` for the scope `file`.")
            )
            #expect(
                try ToolTest.decodedString(missingSha)
                    .hasPrefix("Give the parameter `sha` for the scope `sha`.")
            )
            #expect(
                try ToolTest.decodedString(unknownScope)
                    == "`bogus` is not a valid value for `scope`. Use one of: working, file, sha."
            )
            #expect(
                try ToolTest.decodedString(unknownSeverity)
                    == "`loud` is not a valid value for `severity`. Use one of: error, warning, information, hint."
            )
        }
    }

    @Test
    func theDiagnosticsScopeFileWithNoFileNamesTheParameterAndTheScope() async throws {
        try await Self.withIndexedTool { tool, _ in
            try await ToolTest.expectEachCorrectiveMessage(
                [
                    (
                        GeneratedContent(properties: ["op": "get diagnostics", "scope": "file"]),
                        ["parameter `file`", "scope `file`"]
                    )
                ],
                on: tool
            )
        }
    }

    @Test
    func theDiagnosticsAndTheBlastRadiusGiveOneMessageForTheScopeFileWithNoFile() async throws {
        try await Self.withIndexedTool { tool, context in
            let search = try CodeSearchTool.make(context: CodeContextToolContext(operating: context))
            let diagnostics = try await tool.perform(
                GeneratedContent(properties: ["op": "get diagnostics", "scope": "file"])
            )
            let blastRadius = try await search.perform(
                GeneratedContent(properties: ["op": "get blastradius", "scope": "file"])
            )

            #expect(try ToolTest.decodedString(diagnostics) == (try ToolTest.decodedString(blastRadius)))
        }
    }

    @Test
    func aGitFailureGivesTheCorrectiveOutput() async throws {
        try await Self.withIndexedTool { tool, _ in
            let workingTree = try await tool.perform(
                GeneratedContent(properties: ["op": "get diagnostics", "scope": "working"])
            )
            let unknownCommit = try await tool.perform(
                GeneratedContent(properties: [
                    "op": "get diagnostics", "scope": "sha", "sha": Self.badSha,
                ])
            )

            #expect(try ToolTest.decodedString(workingTree).hasPrefix("A git read failed:"))
            #expect(try ToolTest.decodedString(unknownCommit).hasPrefix("A git read failed:"))
        }
    }
}
