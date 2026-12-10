import Foundation
import Testing

@testable import FoundationModelsCodeContext

/// Proves that the documents of the package name the tool, each operation and
/// each alias that the code gives.
///
/// A new operation, or a new alias, that no document names makes a test here
/// fail. Thus `docs/tools.md` cannot move away from the code.
struct ToolsDocumentationTests {
    /// The root directory of the package.
    private static let packageRoot = PackagePaths.packageRoot

    /// The alias tables of the `code` noun tool, with the name of the tool.
    private static let aliasTables: [(tool: String, verbAliases: [String: String], nounAliases: [String: String])] = [
        (tool: CodeTool.name, verbAliases: CodeTool.verbAliases, nounAliases: CodeTool.nounAliases)
    ]

    /// Reads one document of the package.
    ///
    /// - Parameter relativePath: The path of the document, from the root of the package.
    /// - Returns: The text of the document.
    /// - Throws: An error when the document is not there, or when it is not UTF-8.
    private static func document(at relativePath: String) throws -> String {
        try String(contentsOf: packageRoot.appending(path: relativePath), encoding: .utf8)
    }

    /// `docs/tools.md` names each op string of each tool.
    @Test
    func theToolsDocumentNamesEachOperation() throws {
        let text = try Self.document(at: "docs/tools.md")

        for (tool, operations) in CodeContextTools.operationNames {
            for operation in operations {
                #expect(text.contains(operation), "tool: \(tool), op: \(operation)")
            }
        }
    }

    /// `docs/tools.md` names each operation of the package, so each operation
    /// that is only a field of the group `code` has its field there.
    @Test(arguments: CodeContextGraph.markOperationSets.flatMap(\.operations).map(\.opString))
    func theToolsDocumentNamesTheOperationOfEachField(opString: String) throws {
        let text = try Self.document(at: "docs/tools.md")

        #expect(text.contains("| `\(opString)` |"))
    }

    /// `docs/tools.md` names each verb alias and each noun alias of each tool.
    @Test
    func theToolsDocumentNamesEachAlias() throws {
        let text = try Self.document(at: "docs/tools.md")

        for table in Self.aliasTables {
            for alias in table.verbAliases.keys.sorted() {
                #expect(text.contains(alias), "tool: \(table.tool), verb alias: \(alias)")
            }
            for alias in table.nounAliases.keys.sorted() {
                #expect(text.contains(alias), "tool: \(table.tool), noun alias: \(alias)")
            }
        }
    }

    /// `README.md` names the tool.
    @Test
    func theReadmeNamesEachTool() throws {
        let text = try Self.document(at: "README.md")

        for tool in CodeContextTools.toolNames {
            #expect(text.contains(tool), "tool: \(tool)")
        }
    }
}
