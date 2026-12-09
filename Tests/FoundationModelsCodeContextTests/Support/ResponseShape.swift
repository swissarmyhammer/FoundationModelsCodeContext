import Foundation
import GraphQL

/// The check of a GraphQL response against the selection that made it: the
/// response has no error, its `data` has each field that the selection
/// selects, at each object and each item of a list, and the walk reaches at
/// least one value that is not null.
enum ResponseShape {
    /// What a walk of the data found.
    private struct Walk {
        /// Each place where the data does not have the shape of the
        /// selection.
        var problems: [String] = []

        /// The number of values that are not null at the leaves of the
        /// selection.
        var values = 0

        /// Joins the findings of two walks.
        static func + (first: Walk, second: Walk) -> Walk {
            Walk(problems: first.problems + second.problems, values: first.values + second.values)
        }
    }

    /// Gives each problem of a response.
    ///
    /// - Parameters:
    ///   - response: The JSON object of the response.
    ///   - selectionSet: The selection whose shape `data` must have.
    /// - Returns: The message of each error of the response, each place where
    ///   `data` does not have the shape of the selection, and a problem when
    ///   the walk reaches no value. Empty for a good response.
    static func problems(of response: [String: Any], selecting selectionSet: SelectionSet) -> [String] {
        let errors = (response["errors"] as? [[String: Any]] ?? []).map { error in
            "error: \(error["message"] ?? error)"
        }
        guard let data = response["data"] as? [String: Any] else {
            return errors + ["the response has no data object"]
        }
        let walk = walk(selectionSet, in: data, at: "data")
        return errors + walk.problems + (walk.values == 0 ? ["the walk reaches no value"] : [])
    }

    /// Walks the fields of a selection in one object of the data.
    ///
    /// - Parameters:
    ///   - selectionSet: The selection.
    ///   - object: The object of the data.
    ///   - path: The path of the object in the data, for a problem.
    /// - Returns: What the walk found.
    private static func walk(_ selectionSet: SelectionSet, in object: [String: Any], at path: String) -> Walk {
        selectionSet.selections.reduce(Walk()) { found, selection in
            guard let field = selection as? Field else {
                return found + Walk(problems: ["\(path) selects a fragment"])
            }
            let key = field.alias?.value ?? field.name.value
            guard let value = object[key] else {
                return found + Walk(problems: ["\(path) has no \(key)"])
            }
            return found + walk(value, selecting: field.selectionSet, at: "\(path).\(key)")
        }
    }

    /// Walks one value of the data: null, a list, an object or a leaf.
    ///
    /// - Parameters:
    ///   - value: The value.
    ///   - selectionSet: The selection of the field of the value, or `nil`
    ///     for a leaf field.
    ///   - path: The path of the value in the data, for a problem.
    /// - Returns: What the walk found.
    private static func walk(_ value: Any, selecting selectionSet: SelectionSet?, at path: String) -> Walk {
        switch value {
        case is NSNull:
            return Walk()
        case let list as [Any]:
            return list.enumerated().reduce(Walk()) { found, item in
                found + walk(item.element, selecting: selectionSet, at: "\(path)[\(item.offset)]")
            }
        case let object as [String: Any]:
            return selectionSet.map { selection in walk(selection, in: object, at: path) } ?? Walk(values: 1)
        default:
            return selectionSet == nil ? Walk(values: 1) : Walk(problems: ["\(path) is a leaf, not an object"])
        }
    }
}
