import FoundationModelsExtras
import FoundationModelsMetadataRegistry

/// A call that the `codeContext` GraphQL endpoint refuses.
///
/// The endpoint gives each case in the `errors` list of a response, with its
/// ``code`` in `extensions.code`. The ``message`` tells how to correct the
/// call. A position where no layer has data is not an error: `hover` then
/// gives `null`, and `definition` gives an empty list.
public enum CodeContextGraphError: CodedError, Equatable {
    /// `INVALID_PATH`: the path is empty, is not in the session folder, or
    /// has a `..` component. The payload is the path that the call sent.
    case invalidPath(String)

    /// `INVALID_POSITION`: the line or the column is less than 1. The
    /// payloads are the line and the column that the call sent, with no
    /// column when the call left the column out.
    case invalidPosition(line: Int, column: Int?)

    /// `INVALID_PATTERN`: the regular expression of `grep` does not compile.
    /// The payload is the pattern that the call sent.
    case invalidPattern(String)

    /// `INVALID_AST_QUERY`: `queryAst` cannot run the tree-sitter query: the
    /// language has no grammar, or the query does not compile. The payload
    /// is the reason that the engine gave.
    case invalidASTQuery(String)

    /// `INVALID_TARGET`: the arguments of `blastRadius` do not name one set
    /// of changed files. The payload is what is wrong.
    case invalidTarget(BlastRadiusTargetProblem)

    /// What is wrong with the arguments of `blastRadius`.
    public enum BlastRadiusTargetProblem: Equatable, Sendable {
        /// The call gives no path and no scope.
        case noTarget

        /// The call gives paths and a scope.
        case pathsAndScope

        /// The call gives a symbol, and not exactly one path that is not a
        /// glob.
        case symbolNeedsOnePath
    }

    /// Each code that the endpoint gives: its own codes, in the order of the
    /// cases, then the codes of a page (`PageError` of FoundationModelsExtras:
    /// `INVALID_CURSOR` and `INVALID_PAGE_SIZE`), then the code of a query or
    /// a filter that does not parse (`SearchQueryError` of
    /// FoundationModelsMetadataRegistry: `INVALID_QUERY`). The endpoint gives
    /// no warning code. This is the one list of the codes of the endpoint, for
    /// the code check of the conventions (EXTRAS-9 rule 8).
    public static let codes = [
        invalidPathCode, invalidPositionCode, invalidPatternCode, invalidASTQueryCode, invalidTargetCode,
        PageError.invalidCursor.code, PageError.pageSizeBelowOne.code, SearchQueryError.code,
    ]

    /// The code of ``invalidPath(_:)``.
    private static let invalidPathCode = "INVALID_PATH"

    /// The code of ``invalidPosition(line:column:)``.
    private static let invalidPositionCode = "INVALID_POSITION"

    /// The code of ``invalidPattern(_:)``.
    private static let invalidPatternCode = "INVALID_PATTERN"

    /// The code of ``invalidASTQuery(_:)``.
    private static let invalidASTQueryCode = "INVALID_AST_QUERY"

    /// The code of ``invalidTarget(_:)``.
    private static let invalidTargetCode = "INVALID_TARGET"

    /// The code of the error, for example `INVALID_PATH`.
    public var code: String {
        switch self {
        case .invalidPath: Self.invalidPathCode
        case .invalidPosition: Self.invalidPositionCode
        case .invalidPattern: Self.invalidPatternCode
        case .invalidASTQuery: Self.invalidASTQueryCode
        case .invalidTarget: Self.invalidTargetCode
        }
    }

    /// The message of the error: what is wrong, and how to correct the call.
    public var message: String {
        switch self {
        case .invalidPath(let path):
            "The path \"\(path)\" is not a file in the session folder. Send a path relative to the session folder, "
                + "or an absolute path in it, with no \"..\" component."
        case .invalidPosition(let line, let column):
            "The position line \(line)\(column.map { column in ", column \(column)" } ?? "") is not valid. "
                + "The first line and the first column are 1."
        case .invalidPattern(let pattern):
            "The pattern \"\(pattern)\" is not a regular expression. Send a pattern in the ICU syntax, with each "
                + "special character escaped."
        case .invalidASTQuery(let reason):
            "The tree-sitter query cannot run: \(reason) Send the name of an indexed language and an S-expression "
                + "query of its grammar."
        case .invalidTarget(let problem):
            problem.message
        }
    }
}

extension CodeContextGraphError.BlastRadiusTargetProblem {
    /// What is wrong, and how to correct the call.
    var message: String {
        switch self {
        case .noTarget:
            "Give the files that change: paths, or a scope (working, or a commit or a <from>..<to> range)."
        case .pathsAndScope:
            "Give paths or a scope, not both."
        case .symbolNeedsOnePath:
            "Give symbol only with exactly one path that is not a glob, and with no scope."
        }
    }
}
