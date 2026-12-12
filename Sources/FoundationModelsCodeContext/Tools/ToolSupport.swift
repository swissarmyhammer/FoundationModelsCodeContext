import Foundation
import FoundationModelsExtras
import FoundationModelsMetadataRegistry
import Operations

/// The outcome of one tool operation: a success value, or a corrective
/// message for the model.
///
/// A recoverable failure, for example a symbol that is not in the index, does
/// not throw. `OperationTool` rethrows a thrown error, and that stops the turn
/// of the model. The operation returns `.corrective(_:)` instead, so that the
/// model can correct the call and try again.
internal enum ToolOutcome<Success: Encodable & Sendable>: Encodable, Sendable {
    /// A success. It encodes as the value, with each line and each column
    /// from 1 (see `OneBasedEncoder`).
    case success(Success)

    /// A recoverable failure. It encodes as a bare JSON string that tells the
    /// model what to correct.
    case corrective(String)

    /// A recoverable failure with a shared code of FoundationModelsExtras,
    /// for example `INVALID_CURSOR` of a page. It encodes as the one tool
    /// answer of the error, `CodedError.toolAnswer`: an object with `code`,
    /// `message` and, when there is one, `correction`.
    case coded(any CodedError)

    /// Encodes the outcome.
    ///
    /// `.success(_:)` encodes the value itself, through `OneBasedEncoder`: the
    /// engine counts lines and columns from 0, and the model from 1.
    /// `.corrective(_:)` encodes the message as one JSON string.
    /// `.coded(_:)` encodes the object of `CodedError.toolAnswer`.
    ///
    /// - Parameter encoder: The encoder that receives the outcome.
    /// - Throws: The error that `encoder` throws, or a `DecodingError` when
    ///   the tool answer of a coded error is not an object of strings.
    func encode(to encoder: any Encoder) throws {
        switch self {
        case .success(let value):
            try value.encode(to: OneBasedEncoder(base: encoder))
        case .corrective(let message):
            var container = encoder.singleValueContainer()
            try container.encode(message)
        case .coded(let error):
            var container = encoder.singleValueContainer()
            try container.encode(try JSONDecoder().decode([String: String].self, from: Data(error.toolAnswer.utf8)))
        }
    }
}

/// The result of a position operation, with the position that the operation
/// used.
///
/// It encodes as the result. Only when the operation found the position
/// itself does it add a `position` object with the line, the character and a
/// note; a call with the exact position gives the engine result unchanged.
internal struct PositionedResult<Result: Encodable & Sendable>: Encodable, Sendable {
    /// The engine result.
    let result: Result

    /// The position that the operation used.
    let position: ResolvedPosition

    /// The key that this type adds to the result.
    private enum CodingKeys: String, CodingKey {
        case position
    }

    /// Encodes the result, and the position when it was inferred.
    ///
    /// - Parameter encoder: The encoder that receives the result.
    /// - Throws: The error that `encoder` throws.
    func encode(to encoder: any Encoder) throws {
        try result.encode(to: encoder)
        if position.isInferred {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(position, forKey: .position)
        }
    }
}

/// The model-facing descriptions of the `character` and `symbol` parameters,
/// which each position operation (`Tools/Navigation/`) has.
internal enum PositionGuide {
    /// The description of `character`.
    static let character =
        "The column of the position in its line, in UTF-16 units. The first column is column 1. Leave it out, or give 0, when you do not know it: the operation then finds `symbol` on the line, or uses the first name on the line."

    /// The description of `line`.
    static let line = "The line of the position in the file. The first line is line 1."

    /// The description of `symbol`.
    static let symbol =
        "The name of the symbol at the position, when you do not know the character. The operation finds the name on the line, or on a line near it."
}

/// The model-facing descriptions of the parameters that more than one
/// operation has, so each operation gives the same text for the same
/// parameter.
internal enum ParameterGuide {
    /// The description of `file` in the search operations (`Tools/Search/`).
    static let file = "A file path relative to the workspace root, or absolute in it."

    /// The description of `file` in the navigation operations
    /// (`Tools/Navigation/`),
    /// where `get diagnostics` also takes a glob.
    static let navigationFile = file + " `get diagnostics` also accepts a glob."

    /// The description of `query` in `get symbol`, `search symbols` and
    /// `search code`.
    static let query =
        "Text to search for: a symbol name for `get symbol` and `search symbols`, or free text for `search code`."

    /// The description of `maxResults`.
    static let maxResults = "The maximum number of results to give."

    /// The description of `filter` in `search symbols`: the one filter syntax
    /// of the `searchSymbols` query of the `codeContext` endpoint.
    static let symbolFilter =
        "A filter in the one filter syntax, for example `kind:function` or `path:Sources`. The keys are name, qualifiedName, kind (function, method, type or other) and path."

    /// The description of `includeSource` in the operations that give
    /// locations.
    static let includeSource = "Whether each location also gives its source text."

    /// The description of `sha`, the commit of the scope `sha`.
    static let sha = "The commit of the scope sha: a commit name, or a `<from>..<to>` range."

    /// The description of `paths` in `get blastradius`: the `paths` of the
    /// `blastRadius` query of the `codeContext` endpoint.
    static let blastRadiusPaths =
        "The files that change, as a list, or one string: paths relative to the workspace root, or absolute in it, or globs. Give `paths` or `scope`."

    /// The description of `languages` in `grep code`: the `languages` of the
    /// `grep` field of the `codeContext` endpoint, which takes one value as a
    /// list of one.
    static let grepLanguages =
        "The file extensions of the languages to search, as a list, or one string, with no dot, for example swift. If you give no extension, the operation searches all the languages."

    /// The description of `only` in `get code_actions`: the `only` of the
    /// `codeActions` query of the `codeContext` endpoint, which takes one
    /// value as a list of one.
    static let codeActionKinds =
        "The kinds of code action to keep, as a list, or one string, for example quickfix or refactor. If you give no kind, the operation gives all the kinds."

    /// The description of `file` in `query ast`: the `path` of the `queryAst`
    /// query of the `codeContext` endpoint.
    static let queryAstFile = "Only this file is queried: a path relative to the workspace root, or absolute in it."

    /// The description of `scope` in `get blastradius`: the changes of the
    /// working tree, or of a commit.
    static let blastRadiusScope =
        "The changes to walk from: working (each file that the working tree changes), or a commit name, or a `<from>..<to>` range. Give `paths` or `scope`."

    /// The description of `symbol` in `get callgraph` and `get blastradius`.
    static let graphSymbol =
        "For `get callgraph`: a symbol name, or a `<file>:<line>:<column>` locator with 1-based numbers, whose file is a path relative to the workspace root, or absolute in it. For `get blastradius`: the name of a symbol inside the one path of `paths`."
}

/// The result of `ToolSupport.parseChoice(_:choices:parameter:)`.
internal enum ChoiceParse<T> {
    /// The name matched a choice. The payload is the value of that choice.
    case value(T)

    /// The name matched no choice. The payload is a corrective message that
    /// lists the allowed names.
    case corrective(String)
}

/// Two parse results are equal when they have the same case and the same payload.
extension ChoiceParse: Equatable where T: Equatable {}

/// The shared helpers of the FoundationModels tool operations of this package.
internal enum ToolSupport {
    /// Makes one fused tool from the name, the description, the alias tables
    /// and the operations of a tool.
    ///
    /// The tool fuses its operations into one `OperationTool`, and it gives
    /// its two alias tables to the resolver.
    ///
    /// - Parameters:
    ///   - name: The model-facing name of the tool.
    ///   - description: The model-facing description of the tool.
    ///   - verbAliases: The verb aliases of the tool, from the alias to the
    ///     real verb.
    ///   - nounAliases: The noun aliases of the tool, from the alias to the
    ///     real noun.
    ///   - operations: The operations of the tool, in the order of the fused
    ///     schema.
    ///   - context: The tool context that each operation receives.
    ///   - includesSchemaInInstructions: Whether FoundationModels adds the
    ///     schema of the tool to the prompt.
    /// - Returns: The fused tool, with the alias tables of the tool in its
    ///   resolver.
    /// - Throws: `SchemaFusionError` or `GenerationSchema.SchemaError` when the
    ///   schema fusion fails.
    static func makeOperationTool(
        name: String,
        description: String,
        verbAliases: [String: String],
        nounAliases: [String: String],
        operations: [AnyOperation<CodeContextToolContext>],
        context: CodeContextToolContext,
        includesSchemaInInstructions: Bool
    ) throws -> OperationTool<CodeContextToolContext> {
        try OperationTool(
            name: name,
            description: description,
            context: context,
            operations: operations,
            resolver: OperationResolver(verbAliases: verbAliases, nounAliases: nounAliases),
            includesSchemaInInstructions: includesSchemaInInstructions
        )
    }

    /// Gives the corrective message for a recoverable `CodeContextError`.
    ///
    /// The model can correct a recoverable error itself: it can change a name,
    /// a path, a pattern, a query or a commit, and try again. For these errors
    /// the operation returns the message as `ToolOutcome.corrective(_:)`. For
    /// each other error this function returns `nil`, and the operation throws
    /// the error.
    ///
    /// `.git` is recoverable because a libgit2 read of the repository gives
    /// it, for example in a directory that is not a git repository, or for a
    /// commit that does not exist.
    ///
    /// `.embeddingDisabled` is recoverable because the model can use an
    /// operation that does not need the embedding layer.
    ///
    /// - Parameter error: The error that a `CodeContext` operation threw.
    /// - Returns: The corrective message, or `nil` when the model cannot
    ///   correct the error.
    static func correctiveMessage(for error: CodeContextError) -> String? {
        switch error {
        case .embeddingDisabled:
            "The embedding layer is off for this workspace, thus this operation is not available. Use `grep code` or `search symbols` instead."
        case .notFound(let reason):
            "Not found: \(reason). Make sure that the name or the path is correct, then try again."
        case .pattern(let reason):
            "The pattern is not a valid regular expression: \(reason). Correct the pattern, then try again."
        case .query(let reason):
            "The AST query failed: \(reason). Correct the language or the query, then try again."
        case .git(let reason):
            "A git read failed: \(reason). Make sure that the directory is a git repository and that the commit exists, then try again."
        case .binaryNotFound, .spawnFailed, .handshakeFailed, .timeout, .notRunning, .storage, .embedding, .overlappingRoot:
            nil
        }
    }

    /// Finds the choice whose name matches `raw`.
    ///
    /// The match ignores the letter case, `_` and `-`. Thus `type_definition`,
    /// `typeDefinition`, `TYPE-DEFINITION` and `typedefinition` all match the
    /// name `type_definition`. A table of names is necessary because some
    /// choice types have no usable raw names: `DiagnosticSeverity` has `Int`
    /// raw values.
    ///
    /// - Parameters:
    ///   - raw: The name that the model gave, or `nil` when the model gave no
    ///     name.
    ///   - choices: The allowed names and the value of each name.
    ///   - parameter: The name of the tool parameter, for the corrective
    ///     message.
    /// - Returns: `.value(_:)` with the value of the matching choice, or
    ///   `.corrective(_:)` with a message that lists the allowed names.
    static func parseChoice<T>(_ raw: String?, choices: [(name: String, value: T)], parameter: String) -> ChoiceParse<T> {
        guard let raw else {
            return .corrective("Give the parameter `\(parameter)`. Use one of: \(allowedNames(in: choices)).")
        }
        let key = normalizedChoiceName(raw)
        guard let match = choices.first(where: { normalizedChoiceName($0.name) == key }) else {
            return .corrective("`\(raw)` is not a valid value for `\(parameter)`. Use one of: \(allowedNames(in: choices)).")
        }
        return .value(match.value)
    }

    /// Finds the choice whose name matches `raw`, for an optional parameter.
    ///
    /// When the model gave no name, the result is `.value(nil)`. The operation
    /// then uses the default of the parameter. When the model gave a name, the
    /// match is the same as `parseChoice(_:choices:parameter:)`.
    ///
    /// - Parameters:
    ///   - raw: The name that the model gave, or `nil` when the model gave no
    ///     name.
    ///   - choices: The allowed names and the value of each name.
    ///   - parameter: The name of the tool parameter, for the corrective
    ///     message.
    /// - Returns: `.value(nil)` when `raw` is `nil`, `.value(_:)` with the
    ///   value of the matching choice, or `.corrective(_:)` with a message
    ///   that lists the allowed names.
    static func parseOptionalChoice<T>(
        _ raw: String?,
        choices: [(name: String, value: T)],
        parameter: String
    ) -> ChoiceParse<T?> {
        guard let raw else {
            return .value(nil)
        }
        switch parseChoice(raw, choices: choices, parameter: parameter) {
        case .value(let value):
            return .value(value)
        case .corrective(let message):
            return .corrective(message)
        }
    }

    /// Makes the choice table of an enum whose raw values are the names.
    ///
    /// Each case gives one row: the raw value is the name, and the case is the
    /// value. The rows are in the order of `allCases`.
    ///
    /// - Parameter type: The enum type.
    /// - Returns: The choice table, for `parseChoice(_:choices:parameter:)`.
    static func choiceTable<T: CaseIterable & RawRepresentable>(for type: T.Type) -> [(name: String, value: T)]
    where T.RawValue == String {
        type.allCases.map { (name: $0.rawValue, value: $0) }
    }

    /// Finds the position of a position operation, runs the `CodeContext`
    /// call there, and gives its outcome.
    ///
    /// The model can leave out the column, or give the name of the symbol
    /// instead: `CodeContext.resolvePosition(filePath:line:character:symbol:)`
    /// then finds the position, and the result tells the model which one it
    /// used.
    ///
    /// The model gives the line and the column from 1; `ToolCoordinates`
    /// converts them to the 0-based position that `call` receives. The model
    /// gives the file as the endpoint reads it (`CodeContextToolContext.sessionPath(of:)`),
    /// and `call` receives the path relative to the session folder.
    ///
    /// - Parameters:
    ///   - context: The tool context.
    ///   - file: The file of the position, as the model gave it.
    ///   - line: The 1-based line that the model gave.
    ///   - character: The 1-based column that the model gave, or `nil`.
    ///   - symbol: The symbol name that the model gave, or `nil`.
    ///   - call: The `CodeContext` call at the path relative to the session
    ///     folder and the resolved, 0-based position.
    /// - Returns: The outcome of `call`, as in `outcome(of:)`.
    /// - Throws: The error that `call` threw, when the model cannot correct it.
    static func outcome<Success: Encodable & Sendable>(
        in context: CodeContextToolContext,
        file: String,
        line: Int,
        character: Int?,
        symbol: String?,
        of call: (String, ResolvedPosition) async throws -> Success
    ) async throws -> ToolOutcome<PositionedResult<Success>> {
        try await outcome {
            let path = try context.sessionPath(of: file)
            var position = await context.operating.resolvePosition(
                filePath: path,
                line: ToolCoordinates.zeroBased(line: line),
                character: ToolCoordinates.zeroBased(character: character),
                symbol: symbol
            )
            if let lineNote = ToolCoordinates.lineNote(line) {
                let note = [lineNote, position.note].compactMap { $0 }.joined(separator: " ")
                position = ResolvedPosition(line: position.line, character: position.character, note: note)
            }
            return PositionedResult(result: try await call(path, position), position: position)
        }
    }

    /// Runs one `CodeContext` call and gives its outcome.
    ///
    /// A recoverable `CodeContextError` becomes `.corrective(_:)` with the
    /// message of `correctiveMessage(for:)`. A `PageError` of a page that the
    /// call cuts or of a count below 1, a `CodeContextGraphError` of a path
    /// that is not in the session folder, and a `SearchQueryError` of a filter
    /// that does not parse, become `.coded(_:)`, with their shared code. Each
    /// other error is thrown again.
    ///
    /// - Parameter call: The `CodeContext` call.
    /// - Returns: `.success(_:)` with the result of `call`, or
    ///   `.corrective(_:)` or `.coded(_:)` when `call` threw a recoverable
    ///   error.
    /// - Throws: The error that `call` threw, when the model cannot correct it.
    static func outcome<Success: Encodable & Sendable>(
        of call: () async throws -> Success
    ) async throws -> ToolOutcome<Success> {
        do {
            return .success(try await call())
        } catch let error as PageError {
            return .coded(error)
        } catch let error as CodeContextGraphError {
            return .coded(error)
        } catch let error as SearchQueryError {
            return .coded(error)
        } catch let error as CodeContextError {
            guard let message = correctiveMessage(for: error) else {
                throw error
            }
            return .corrective(message)
        }
    }

    /// Runs one `CodeContext` call with a parsed choice and gives its outcome.
    ///
    /// When `parse` is `.corrective(_:)`, the call does not run, and the
    /// outcome is the same corrective message. When `parse` is `.value(_:)`,
    /// the call runs with the value, as in `outcome(of:)`.
    ///
    /// - Parameters:
    ///   - parse: The result of the parse of a choice parameter.
    ///   - call: The `CodeContext` call. It receives the parsed value.
    /// - Returns: `.success(_:)` with the result of `call`, or
    ///   `.corrective(_:)` when the parse failed or `call` threw a recoverable
    ///   error.
    /// - Throws: The error that `call` threw, when the model cannot correct it.
    static func outcome<Choice, Success: Encodable & Sendable>(
        after parse: ChoiceParse<Choice>,
        of call: (Choice) async throws -> Success
    ) async throws -> ToolOutcome<Success> {
        switch parse {
        case .corrective(let message):
            return .corrective(message)
        case .value(let choice):
            return try await outcome { try await call(choice) }
        }
    }

    /// Gives the names of `choices`, in table order, with a comma between
    /// each two names.
    ///
    /// - Parameter choices: The choice table.
    /// - Returns: The list of names, for a corrective message.
    private static func allowedNames<T>(in choices: [(name: String, value: T)]) -> String {
        choices.map(\.name).joined(separator: ", ")
    }

    /// Makes a choice name comparable: all lowercase, with no `_` and no `-`.
    ///
    /// - Parameter name: A choice name, or the name that the model gave.
    /// - Returns: The comparable form of `name`.
    private static func normalizedChoiceName(_ name: String) -> String {
        String(name.lowercased().filter { $0 != "_" && $0 != "-" })
    }
}
