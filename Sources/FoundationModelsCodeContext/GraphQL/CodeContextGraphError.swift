import FoundationModelsExtras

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

    /// Each code that the endpoint gives: its own codes, in the order of the
    /// cases, then the codes of a page (`PageError` of FoundationModelsExtras:
    /// `INVALID_CURSOR` and `INVALID_PAGE_SIZE`). The endpoint gives no
    /// warning code. This is the one list of the codes of the endpoint, for
    /// the code check of the conventions (EXTRAS-9 rule 8).
    public static let codes = [
        invalidPathCode, invalidPositionCode, PageError.invalidCursor.code, PageError.pageSizeBelowOne.code,
    ]

    /// The code of ``invalidPath(_:)``.
    private static let invalidPathCode = "INVALID_PATH"

    /// The code of ``invalidPosition(line:column:)``.
    private static let invalidPositionCode = "INVALID_POSITION"

    /// The code of the error, for example `INVALID_PATH`.
    public var code: String {
        switch self {
        case .invalidPath: Self.invalidPathCode
        case .invalidPosition: Self.invalidPositionCode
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
        }
    }
}
