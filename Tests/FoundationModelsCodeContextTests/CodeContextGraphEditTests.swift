import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Tests for the fields of the `codeContext` endpoint that only a live
/// language server answers: `CodeFile.diagnostics`, `Position.codeActions`
/// and `Position.renameEdits`, and the `CodeDiagnostic`, `CodeAction` and
/// `FileEdit` objects with their `file` and `symbol` edges.
///
/// Each test runs a Rust fixture with ``FakeRustServer``, and scripts the
/// fake connection of the server. Each line and each column of the endpoint
/// starts at 1; the fake connection takes and gives the 0-based positions of
/// the language server protocol.
struct CodeContextGraphEditTests {
    // MARK: - Constants

    /// The Rust file of the fixture, relative to the session folder.
    private static let fixtureFile = "lib.rs"

    /// The fixture: one function, `greet`, on the lines 1 to 3.
    private static let fixtureSource = "fn greet() -> i32 {\n    1\n}\n"

    /// The name of the one symbol of the fixture.
    private static let symbolName = "greet"

    /// The 0-based range of the literal `1` on the second line.
    private static let literalRange = LSPRange(
        start: Position(line: 1, character: 4), end: Position(line: 1, character: 5))

    /// The 1-based line of ``literalRange``.
    private static let literalLine = 2

    /// The 1-based start column of ``literalRange``.
    private static let literalColumn = 5

    /// The 1-based end column of ``literalRange``.
    private static let literalEndColumn = 6

    /// The 0-based range of the name `greet` on the first line.
    private static let nameRange = LSPRange(
        start: Position(line: 0, character: 3), end: Position(line: 0, character: 8))

    /// The 1-based line of ``nameRange``.
    private static let nameLine = 1

    /// The 1-based start column of ``nameRange``.
    private static let nameColumn = 4

    /// The 1-based end column of ``nameRange``.
    private static let nameEndColumn = 9

    /// The new name of the rename.
    private static let newName = "welcome"

    /// The code of ``error``.
    private static let errorCode = "E0308"

    /// The source of ``error``.
    private static let errorSource = "rustc"

    /// The message of ``error``.
    private static let errorMessage = "mismatched types"

    /// The error that the fake server reports on ``literalRange``.
    private static let error = Diagnostic(
        range: literalRange, severity: .error, code: errorCode, source: errorSource, message: errorMessage)

    /// The hint that the fake server reports on ``literalRange``. The
    /// default floor of `diagnostics` leaves it out.
    private static let hint = Diagnostic(
        range: literalRange, severity: .hint, code: nil, source: nil, message: "consider a constant")

    /// The text that the code action writes on ``literalRange``.
    private static let actionText = "2"

    /// The code action that the fake server gives.
    private static let actionTitle = "Replace the literal"

    /// The kind of the code action.
    private static let actionKind = "quickfix"

    /// The selection of each field of a `FileEdit`, with its edges.
    private static let fileEditSelection =
        "path startLine startColumn endLine endColumn newText file { path } symbol { name }"

    // MARK: - CodeFile.diagnostics

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileDiagnosticsGivesEachDiagnosticOfTheFileFromTheDefaultFloor() async throws {
        try await Self.withScriptedGraph { graph, _ in
            let diagnostics = try await Self.diagnostics(
                selecting: "path line column endLine endColumn severity message source code", on: graph)

            #expect(
                diagnostics as NSArray == [
                    [
                        "path": Self.fixtureFile, "line": Self.literalLine, "column": Self.literalColumn,
                        "endLine": Self.literalLine, "endColumn": Self.literalEndColumn, "severity": "ERROR",
                        "message": Self.errorMessage, "source": Self.errorSource, "code": Self.errorCode,
                    ]
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func fileDiagnosticsWithAHintSeverityAlsoGivesTheHint() async throws {
        try await Self.withScriptedGraph { graph, _ in
            let diagnostics = try await Self.diagnostics(
                arguments: "(severity: HINT)", selecting: "severity", on: graph)

            #expect(diagnostics as NSArray == [["severity": "ERROR"], ["severity": "HINT"]])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func aDiagnosticHasItsFileAndTheSymbolThatHoldsIt() async throws {
        try await Self.withScriptedGraph { graph, _ in
            let diagnostics = try await Self.diagnostics(selecting: "file { path } symbol { name }", on: graph)

            #expect(
                diagnostics as NSArray == [["file": ["path": Self.fixtureFile], "symbol": ["name": Self.symbolName]]])
        }
    }

    // MARK: - Position.codeActions

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func codeActionsGivesEachActionWithItsEdits() async throws {
        try await Self.withScriptedGraph { graph, _ in
            let position = try await Self.positionOfTheLiteral(
                selecting: "codeActions(endLine: \(Self.literalLine), endColumn: \(Self.literalEndColumn)) "
                    + "{ title kind isPreferred edits { \(Self.fileEditSelection) } }",
                on: graph)

            #expect(
                position["codeActions"] as? NSArray == [
                    [
                        "title": Self.actionTitle, "kind": Self.actionKind, "isPreferred": true,
                        "edits": [Self.literalEdit(newText: Self.actionText)],
                    ]
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func codeActionsSendsTheRangeFromThePositionToTheEnd() async throws {
        try await Self.withScriptedGraph { graph, script in
            _ = try await Self.positionOfTheLiteral(
                selecting: "codeActions(endLine: \(Self.literalLine), endColumn: \(Self.literalEndColumn)) { title }",
                on: graph)

            #expect(await script.codeActionRanges() == [Self.literalRange])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func codeActionsSendsTheKindsThatOnlyKeeps() async throws {
        try await Self.withScriptedGraph { graph, script in
            _ = try await Self.positionOfTheLiteral(
                selecting: "codeActions(only: [\"\(Self.actionKind)\"]) { title }", on: graph)

            #expect(await script.codeActionKinds() == [[Self.actionKind]])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func codeActionsWithNoOnlySendsNoKinds() async throws {
        try await Self.withScriptedGraph { graph, script in
            _ = try await Self.positionOfTheLiteral(selecting: "codeActions { title }", on: graph)

            #expect(await script.codeActionKinds() == [nil])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func codeActionsWithNoEndSendsTheEmptyRangeAtThePosition() async throws {
        try await Self.withScriptedGraph { graph, script in
            _ = try await Self.positionOfTheLiteral(selecting: "codeActions { title }", on: graph)

            #expect(
                await script.codeActionRanges() == [
                    LSPRange(start: Self.literalRange.start, end: Self.literalRange.start)
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func codeActionsRefusesAnEndLineBelowOne() async throws {
        try await Self.withScriptedGraph { graph, _ in
            let response = try await CodeContextGraphTests.run(
                "{ position(path: \"\(Self.fixtureFile)\", line: \(Self.literalLine), column: \(Self.literalColumn)) "
                    + "{ codeActions(endLine: 0) { title } } }",
                on: graph)

            #expect(try CodeContextGraphTests.codes(of: response) == ["INVALID_POSITION"])
        }
    }

    // MARK: - Position.renameEdits

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func renameEditsGivesEachEditOfTheRename() async throws {
        try await Self.withScriptedGraph { graph, _ in
            let edits = try await Self.renameEdits(on: graph)

            #expect(
                edits as NSArray == [
                    [
                        "path": Self.fixtureFile, "startLine": Self.nameLine, "startColumn": Self.nameColumn,
                        "endLine": Self.nameLine, "endColumn": Self.nameEndColumn, "newText": Self.newName,
                        "file": ["path": Self.fixtureFile], "symbol": ["name": Self.symbolName],
                    ]
                ])
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func renameEditsWritesNoFile() async throws {
        try await Self.withScriptedGraph { graph, script in
            _ = try await Self.renameEdits(on: graph)

            #expect(try await script.fixtureText() == Self.fixtureSource)
        }
    }

    @Test(.timeLimit(.minutes(testTimeLimitMinutes)))
    func renameEditsIsEmptyWhenTheServerCannotRename() async throws {
        try await CodeContextGraphTests.withRustGraph(source: Self.fixtureSource, file: Self.fixtureFile) { graph, _ in
            let edits = try await Self.renameEdits(on: graph)

            #expect(edits.isEmpty)
        }
    }

    // MARK: - Helpers

    /// Gives the `FileEdit` of ``literalRange`` as the endpoint gives it with
    /// ``fileEditSelection``.
    ///
    /// - Parameter newText: The text of the edit.
    /// - Returns: The object of the edit.
    private static func literalEdit(newText: String) -> [String: Any] {
        [
            "path": fixtureFile, "startLine": literalLine, "startColumn": literalColumn, "endLine": literalLine,
            "endColumn": literalEndColumn, "newText": newText, "file": ["path": fixtureFile],
            "symbol": ["name": symbolName],
        ]
    }

    /// Runs `CodeFile.diagnostics` of the fixture and reads the list.
    ///
    /// - Parameters:
    ///   - arguments: The arguments of the field, with their parentheses, or
    ///     none.
    ///   - selection: The selection of each `CodeDiagnostic`.
    ///   - graph: The endpoint.
    /// - Returns: The diagnostics.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func diagnostics(
        arguments: String = "", selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [[String: Any]] {
        let data = try await CodeContextGraphTests.data(
            of: "{ file(path: \"\(fixtureFile)\") { diagnostics\(arguments) { \(selection) } } }", on: graph)
        let file = try #require(data["file"] as? [String: Any])
        return try #require(file["diagnostics"] as? [[String: Any]])
    }

    /// Runs `position` at the literal of the fixture.
    ///
    /// - Parameters:
    ///   - selection: The selection of the `Position`.
    ///   - graph: The endpoint.
    /// - Returns: The `Position` object.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func positionOfTheLiteral(
        selecting selection: String, on graph: CodeContextGraph
    ) async throws -> [String: Any] {
        let data = try await CodeContextGraphTests.data(
            of: "{ position(path: \"\(fixtureFile)\", line: \(literalLine), column: \(literalColumn)) { \(selection) } }",
            on: graph)
        return try #require(data["position"] as? [String: Any])
    }

    /// Runs `Position.renameEdits` at the name of the function, with
    /// ``newName``.
    ///
    /// - Parameter graph: The endpoint.
    /// - Returns: The edits.
    /// - Throws: A fault of the endpoint, or a failure of `#require`.
    private static func renameEdits(on graph: CodeContextGraph) async throws -> [[String: Any]] {
        let data = try await CodeContextGraphTests.data(
            of: "{ position(path: \"\(fixtureFile)\", line: \(nameLine), column: \(nameColumn)) "
                + "{ renameEdits(newName: \"\(newName)\") { \(fileEditSelection) } } }",
            on: graph)
        let position = try #require(data["position"] as? [String: Any])
        return try #require(position["renameEdits"] as? [[String: Any]])
    }

    /// Runs the fixture with a Rust server whose fake connection reports
    /// ``error`` and ``hint``, gives one code action on ``literalRange``, and
    /// renames ``nameRange``, and gives the endpoint and the script to
    /// `body`.
    ///
    /// - Parameter body: The test body.
    /// - Throws: The error of the setup or of `body`.
    private static func withScriptedGraph(
        _ body: (CodeContextGraph, ConnectionScript) async throws -> Void
    ) async throws {
        let script = ConnectionScript()
        let configure: @Sendable (FakeLanguageServerConnection, URL) async -> Void = { connection, root in
            await script.configure(connection, root: root)
        }
        try await CodeContextGraphTests.withRustGraph(
            source: fixtureSource, file: fixtureFile, configureConnection: configure
        ) { graph, _ in
            try await body(graph, script)
        }
    }

    /// The script of the fake connection of a test: it scripts each
    /// connection that the context makes, and keeps the last one and the
    /// workspace root for the checks of the test.
    private actor ConnectionScript {
        /// The last connection that the context made.
        private var connection: FakeLanguageServerConnection?

        /// The workspace root of the context.
        private var root: URL?

        /// Scripts a connection, and keeps it and the workspace root.
        ///
        /// - Parameters:
        ///   - connection: The new connection.
        ///   - root: The workspace root.
        func configure(_ connection: FakeLanguageServerConnection, root: URL) async {
            self.connection = connection
            self.root = root
            let fileURI = root.appendingPathComponent(CodeContextGraphEditTests.fixtureFile).absoluteString
            await connection.setPullDiagnosticsResult(
                .success([CodeContextGraphEditTests.error, CodeContextGraphEditTests.hint]))
            await connection.setCodeActionsResult(
                .success([
                    CodeActionItem(
                        title: CodeContextGraphEditTests.actionTitle, kind: CodeContextGraphEditTests.actionKind,
                        diagnostics: nil, isPreferred: true,
                        edit: WorkspaceEdit(changes: [
                            fileURI: [
                                TextEdit(
                                    range: CodeContextGraphEditTests.literalRange,
                                    newText: CodeContextGraphEditTests.actionText)
                            ]
                        ]),
                        command: nil, data: nil)
                ]))
            await connection.setPrepareRenameResult(
                .success(PrepareRenameResult(range: CodeContextGraphEditTests.nameRange, placeholder: nil)))
            await connection.setRenameResult(
                .success(
                    WorkspaceEdit(changes: [
                        fileURI: [
                            TextEdit(range: CodeContextGraphEditTests.nameRange, newText: CodeContextGraphEditTests.newName)
                        ]
                    ])))
        }

        /// Gives the range of each code action request of the last
        /// connection, in call order.
        ///
        /// - Returns: The 0-based ranges.
        func codeActionRanges() async -> [LSPRange] {
            await connection?.calls.compactMap { call in
                if case .codeActions(_, let range, _, _) = call { range } else { nil }
            } ?? []
        }

        /// Gives the kinds that each code action request of the last
        /// connection asked for, in call order.
        ///
        /// - Returns: The `only` of each request, or `nil` for a request that
        ///   asked for each kind.
        func codeActionKinds() async -> [[String]?] {
            await connection?.calls.compactMap { call in
                if case .codeActions(_, _, _, let only) = call { Optional(only) } else { nil }
            } ?? []
        }

        /// Reads the text of the fixture file in the workspace.
        ///
        /// - Returns: The text.
        /// - Throws: A failure of `#require` when no connection was made, or
        ///   an error of the read.
        func fixtureText() throws -> String {
            let root = try #require(root)
            return try String(
                contentsOf: root.appendingPathComponent(CodeContextGraphEditTests.fixtureFile), encoding: .utf8)
        }
    }
}
