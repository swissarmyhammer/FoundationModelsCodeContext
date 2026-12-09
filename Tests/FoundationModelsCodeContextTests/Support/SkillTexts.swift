import Foundation
import Testing

/// One GraphQL document of a skill text: the body of one fenced `graphql`
/// block of a Markdown file under `Documentation/skills`.
struct SkillDocument: Sendable, CustomTestStringConvertible {
    /// The path of the Markdown file, relative to the skills directory.
    let file: String

    /// The text of the document.
    let text: String

    /// The file and the document, for the name of a test case.
    var testDescription: String { "\(file): \(text)" }
}

/// One call of an operation of the `code` tool in a skill text: a snippet
/// call `tools.code.<name>({ … })`, or a direct call `code({ op: "<op>", … })`.
struct SkillToolCall: Sendable, CustomTestStringConvertible {
    /// The path of the Markdown file, relative to the skills directory.
    let file: String

    /// The name of the operation as the text writes it: the snippet name, or
    /// the `op` of a direct call.
    let name: String

    /// The arguments of the call other than `op`, as the text of a JSON
    /// object.
    let arguments: String

    /// The file, the name and the arguments, for the name of a test case.
    var testDescription: String { "\(file): \(name)(\(arguments))" }
}

/// Reads the skill texts of `Documentation/skills`: their GraphQL documents
/// and their calls of the `code` tool, straight out of the Markdown, so a
/// test runs what the text says.
enum SkillTexts {
    /// The directory of the skill texts.
    static let directory = PackagePaths.packageRoot.appending(path: "Documentation/skills")

    /// The extension of a skill text.
    private static let markdownExtension = "md"

    /// A fenced `graphql` block. The capture is the document.
    private static var graphQLBlock: Regex<(Substring, Substring)> { /```graphql\n([\s\S]*?)```/ }

    /// A snippet call `tools.code.<name>({ … })`. The captures are the name
    /// and the object of the arguments.
    private static var snippetCall: Regex<(Substring, Substring, Substring)> { /tools\.code\.([A-Za-z]+)\((\{[^}]*\})\)/ }

    /// A direct call `code({ op: "<op>", … })`, not preceded by a name or a
    /// dot. The captures are the op and the other arguments.
    private static var directCall: Regex<(Substring, Substring, Substring)> {
        /(?:^|[^\w.])code\(\{\s*op:\s*"([^"]+)"\s*,?\s*([^}]*)\}\)/
    }

    /// A key of a JavaScript object literal with no quotes, after `{` or `,`.
    /// The captures are the text before the key and the key.
    private static var bareKey: Regex<(Substring, Substring, Substring)> { /([{,]\s*)([A-Za-z_]\w*)\s*:/ }

    /// Gives each GraphQL document of the skill texts, in the order of the
    /// files and of the text.
    ///
    /// - Returns: The documents.
    /// - Throws: An error of the file system.
    static func documents() throws -> [SkillDocument] {
        try markdownFiles().flatMap { file in
            file.text.matches(of: graphQLBlock).map { match in
                SkillDocument(file: file.path, text: String(match.1))
            }
        }
    }

    /// Gives each call of the `code` tool of the skill texts: the snippet
    /// calls, then the direct calls, of each file.
    ///
    /// - Returns: The calls, with their arguments as JSON object text.
    /// - Throws: An error of the file system.
    static func toolCalls() throws -> [SkillToolCall] {
        try markdownFiles().flatMap { file in
            let snippets = file.text.matches(of: snippetCall).map { match in
                SkillToolCall(file: file.path, name: String(match.1), arguments: jsonObject(of: String(match.2)))
            }
            let directs = file.text.matches(of: directCall).map { match in
                SkillToolCall(file: file.path, name: String(match.1), arguments: jsonObject(of: "{\(match.2)}"))
            }
            return snippets + directs
        }
    }

    /// Gives the JSON text of a JavaScript object literal whose keys have no
    /// quotes and whose values are JSON values.
    ///
    /// - Parameter literal: The object literal, for example
    ///   `{ query: "greet" }`.
    /// - Returns: The JSON text, for example `{ "query": "greet" }`.
    private static func jsonObject(of literal: String) -> String {
        literal.replacing(bareKey) { match in "\(match.1)\"\(match.2)\":" }
    }

    /// Reads each Markdown file under ``directory``, sorted by its path.
    ///
    /// - Returns: The path of each file, relative to ``directory``, and its
    ///   text.
    /// - Throws: An error of the file system.
    private static func markdownFiles() throws -> [(path: String, text: String)] {
        let root = directory.standardizedFileURL.path + "/"
        let items = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?.allObjects ?? []
        let files = items.compactMap { item in item as? URL }.filter { url in url.pathExtension == markdownExtension }
        return try files.map { url in
            (String(url.standardizedFileURL.path.dropFirst(root.count)), try String(contentsOf: url, encoding: .utf8))
        }.sorted { first, second in first.path < second.path }
    }
}
