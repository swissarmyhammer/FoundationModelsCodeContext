import FoundationModelsExtras
import GraphQL

/// A document in the group form of the unified GraphQL namespace of a host,
/// `{ <group> { … } }` or `mutation { <group> { … } }`, and the document that
/// runs its inner selection on the endpoint that the group delegates to.
///
/// Each field of a group delegates to one root field of its endpoint
/// (`GraphQLCatalogGroup.standardFields` and `extraFields`), for example the
/// standard `search` of the group `code` to `searchSymbols`. The endpoint
/// document selects each root field under the response key of the group
/// field, so its `data` has the shape of the inner selection.
struct GroupDocument {
    /// The document for the endpoint: each field of the inner selection, with
    /// the name of its root field and the response key of the group field.
    let endpointText: String

    /// The inner selection of the group field, whose shape the `data` of the
    /// endpoint response has.
    let selectionSet: SelectionSet

    /// Reads a document in the group form and makes the document for the
    /// endpoint of the group.
    ///
    /// - Parameters:
    ///   - text: The document in the group form.
    ///   - group: The group that the document selects.
    /// - Throws: A `GraphQLError` for a syntax error, and a
    ///   ``GroupDocumentError`` for a document that is not one operation on
    ///   the group with only fields of the group.
    init(text: String, group: GraphQLCatalogGroup) throws {
        let document = try parse(source: text)
        guard document.definitions.count == 1, let operation = document.definitions.first as? OperationDefinition,
            operation.variableDefinitions.isEmpty
        else {
            throw GroupDocumentError.notOneOperation
        }
        guard operation.selectionSet.selections.count == 1,
            let groupField = operation.selectionSet.selections.first as? Field, groupField.name.value == group.name,
            let selectionSet = groupField.selectionSet
        else {
            throw GroupDocumentError.notTheGroup(group.name)
        }
        let rootFields = try Self.rootFields(of: operation.operation, in: group)
        let fields = try selectionSet.selections.map { selection in
            try Self.endpointField(of: selection, rootFields: rootFields)
        }
        self.endpointText = try Self.keyword(of: operation.operation) + "{ " + fields.joined(separator: " ") + " }"
        self.selectionSet = selectionSet
    }

    /// Gives the root field of each field of the group, for one kind of
    /// operation.
    ///
    /// - Parameters:
    ///   - kind: The kind of the operation.
    ///   - group: The group.
    /// - Returns: The root field, by the name of the group field.
    /// - Throws: ``GroupDocumentError/subscription`` for a subscription.
    private static func rootFields(of kind: OperationType, in group: GraphQLCatalogGroup) throws -> [String: String] {
        switch kind {
        case .query:
            group.standardFields.query.merging(group.extraFields.query) { standard, _ in standard }
        case .mutation:
            group.standardFields.mutation.merging(group.extraFields.mutation) { standard, _ in standard }
        case .subscription:
            throw GroupDocumentError.subscription
        }
    }

    /// Gives the keyword of an endpoint document of one kind of operation.
    ///
    /// - Parameter kind: The kind of the operation.
    /// - Returns: No keyword for a query, and `mutation ` for a mutation.
    /// - Throws: ``GroupDocumentError/subscription`` for a subscription.
    private static func keyword(of kind: OperationType) throws -> String {
        switch kind {
        case .query: ""
        case .mutation: "mutation "
        case .subscription: throw GroupDocumentError.subscription
        }
    }

    /// Gives the text of one field of the inner selection for the endpoint:
    /// `<response key>: <root field>(<arguments>) <selection>`, printed from
    /// the syntax tree of the group document.
    ///
    /// - Parameters:
    ///   - selection: The field of the group.
    ///   - rootFields: The root field of each field of the group.
    /// - Returns: The text of the field.
    /// - Throws: ``GroupDocumentError`` for a selection that is not a field of
    ///   the group, or a field with a directive.
    private static func endpointField(of selection: any Selection, rootFields: [String: String]) throws -> String {
        guard let field = selection as? Field, field.directives.isEmpty else {
            throw GroupDocumentError.notAField
        }
        guard let rootField = rootFields[field.name.value] else {
            throw GroupDocumentError.unknownField(field.name.value)
        }
        let key = field.alias?.value ?? field.name.value
        let arguments = field.arguments.map { argument in print(ast: argument) }
        let printedArguments = arguments.isEmpty ? "" : "(\(arguments.joined(separator: ", ")))"
        let printedSelection = field.selectionSet.map { selectionSet in " " + print(ast: selectionSet) } ?? ""
        return "\(key): \(rootField)\(printedArguments)\(printedSelection)"
    }
}

/// Why a document is not one that ``GroupDocument`` can run on the endpoint
/// of its group.
enum GroupDocumentError: Error, Equatable {
    /// The document is not one operation with no variables.
    case notOneOperation

    /// The operation does not select only the group of this name.
    case notTheGroup(String)

    /// The operation is a subscription, which a group document does not run.
    case subscription

    /// The inner selection holds a fragment, or a field with a directive.
    case notAField

    /// The group has no field of this name.
    case unknownField(String)
}
