import Foundation

/// The text of one file of the session folder, or of one chunk, read by its
/// UTF-8 bytes: the 0-based line and the 0-based UTF-16 column of a byte
/// offset, the text of a line, and the text of a byte range.
///
/// The index and tree-sitter give byte offsets, and the `codeContext`
/// endpoint gives lines and UTF-16 columns. A line ends at `\n`, as in the
/// chunker of the index.
struct CodeContextGraphFileText: Sendable {
    /// The byte of the end of a line.
    private static let newline = UInt8(ascii: "\n")

    /// The UTF-8 bytes of the text.
    private let bytes: [UInt8]

    /// The byte offset of the start of each line, the first line first.
    private let lineStarts: [Int]

    /// Makes the reader of a text.
    ///
    /// - Parameter text: The text.
    init(_ text: String) {
        let bytes = Array(text.utf8)
        self.bytes = bytes
        lineStarts = [0] + bytes.indices.filter { index in bytes[index] == Self.newline }.map { index in index + 1 }
    }

    /// Reads the text of a file.
    ///
    /// - Parameter url: The URL of the file.
    /// - Returns: The reader, or `nil` when the file cannot be read as UTF-8
    ///   text, as a file that left the folder after the index read it.
    static func contents(of url: URL) -> CodeContextGraphFileText? {
        (try? String(contentsOf: url, encoding: .utf8)).map(CodeContextGraphFileText.init)
    }

    /// Gives the line and the column of a byte offset.
    ///
    /// - Parameter offset: The byte offset, from 0 to the count of the bytes.
    /// - Returns: The 0-based line, and the 0-based UTF-16 column on it.
    func position(ofByte offset: Int) -> (line: Int, column: Int) {
        let clamped = min(max(offset, 0), bytes.count)
        let line = (lineStarts.lastIndex { start in start <= clamped }) ?? 0
        return (line, utf16Count(of: lineStarts[line]..<clamped))
    }

    /// Gives the byte offset of the start of a line.
    ///
    /// - Parameter line: The 0-based line.
    /// - Returns: The byte offset, or `nil` for a line past the end.
    func byteOffset(ofLine line: Int) -> Int? {
        lineStarts.indices.contains(line) ? lineStarts[line] : nil
    }

    /// Gives the text of a line, with no `\n` at its end.
    ///
    /// - Parameter line: The 0-based line.
    /// - Returns: The text, or `nil` for a line past the end.
    func text(ofLine line: Int) -> String? {
        guard let start = byteOffset(ofLine: line) else {
            return nil
        }
        let end = byteOffset(ofLine: line + 1).map { next in next - 1 } ?? bytes.count
        return text(of: start..<end)
    }

    /// Gives the text of a byte range.
    ///
    /// - Parameter range: The byte range. A range past the end is cut at the
    ///   end.
    /// - Returns: The text.
    func text(of range: Range<Int>) -> String {
        String(decoding: bytes[clamped(range)], as: UTF8.self)
    }

    /// Counts the UTF-16 code units of a byte range.
    ///
    /// - Parameter range: The byte range.
    /// - Returns: The count.
    private func utf16Count(of range: Range<Int>) -> Int {
        text(of: range).utf16.count
    }

    /// Cuts a byte range at the ends of the text.
    ///
    /// - Parameter range: The byte range.
    /// - Returns: The part of the range in the text.
    private func clamped(_ range: Range<Int>) -> Range<Int> {
        range.clamped(to: 0..<bytes.count)
    }
}
