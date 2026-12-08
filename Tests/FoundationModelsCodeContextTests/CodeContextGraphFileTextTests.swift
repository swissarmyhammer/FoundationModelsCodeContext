import Testing

@testable import FoundationModelsCodeContext

/// Tests for `CodeContextGraphFileText`: the line and the UTF-16 column of a
/// byte offset, and the text of a line.
struct CodeContextGraphFileTextTests {
    /// A text of two lines whose second line has a character of two UTF-8
    /// bytes and one UTF-16 unit (`é`) and a character of four UTF-8 bytes
    /// and two UTF-16 units (`𝒳`) before the word `end`.
    private static let text = "first\nlet é𝒳 = end"

    /// The byte offset of the word `end`: six bytes of the first line, then
    /// `let ` (4), `é` (2), `𝒳` (4) and ` = ` (3).
    private static let endByte = 19

    /// The 0-based UTF-16 column of the word `end`: `let ` (4), `é` (1), `𝒳`
    /// (2) and ` = ` (3).
    private static let endColumn = 10

    @Test
    func aByteOffsetOnTheSecondLineIsOnLineOne() {
        #expect(CodeContextGraphFileText(Self.text).position(ofByte: Self.endByte).line == 1)
    }

    @Test
    func theColumnOfAByteOffsetCountsUTF16Units() {
        #expect(CodeContextGraphFileText(Self.text).position(ofByte: Self.endByte).column == Self.endColumn)
    }

    @Test
    func theTextOfALineHasNoNewline() {
        #expect(CodeContextGraphFileText(Self.text).text(ofLine: 0) == "first")
    }

    @Test
    func aLinePastTheEndHasNoText() {
        #expect(CodeContextGraphFileText(Self.text).text(ofLine: 2) == nil)
    }

    @Test
    func theByteOffsetOfTheSecondLineFollowsTheFirstNewline() {
        #expect(CodeContextGraphFileText(Self.text).byteOffset(ofLine: 1) == "first\n".utf8.count)
    }
}
