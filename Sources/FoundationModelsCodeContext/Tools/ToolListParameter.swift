import FoundationModels
import Operations

/// The one place where a tool operation reads a parameter that is a list on
/// the `codeContext` endpoint.
///
/// A GraphQL list argument takes one value as a list of one, so a model that
/// has one value often sends it bare. An operation whose parameter is a list
/// of texts decodes the text or the list itself (`strings(in:forProperty:)`),
/// not the tool that hosts it, thus each `OperationTool` that hosts the
/// operation takes both shapes through `perform(_:)`. (`call(arguments:)`
/// refuses these operations as GraphQL only, whatever the payload.)
///
/// `@Generable` synthesizes a decoding that reads a list only as a list, so
/// the operations that have such a parameter conform to `Generable` by hand,
/// with the helpers of this type: the macro `@Operation` reads their stored
/// properties as before, and the fused schema of the tool comes from that
/// metadata.
internal enum ToolListParameter {
    /// Reads one parameter that is a list of texts, as a list or as one text.
    ///
    /// - Parameters:
    ///   - content: The decoded payload of the operation.
    ///   - name: The canonical name of the parameter.
    /// - Returns: The list; a list of one for a text; `nil` when the parameter
    ///   is absent or null.
    /// - Throws: An error when the parameter is neither a text nor a list of
    ///   texts.
    static func strings(in content: GeneratedContent, forProperty name: String) throws -> [String]? {
        guard let value = try content.value(GeneratedContent?.self, forProperty: name) else {
            return nil
        }
        switch value.kind {
        case .null:
            return nil
        case .string(let text):
            return [text]
        default:
            return try value.value([String].self)
        }
    }

    /// Builds the content of an operation from its parameters, with no key for
    /// a parameter that is `nil`.
    ///
    /// - Parameter parameters: Each parameter as its canonical name and its
    ///   value, in declaration order.
    /// - Returns: The content with the keys that hold a value.
    static func content(of parameters: [(String, (any ConvertibleToGeneratedContent)?)]) -> GeneratedContent {
        let present = parameters.compactMap { name, value in value.map { value in (name, value) } }
        return GeneratedContent(properties: present, uniquingKeysWith: { first, _ in first })
    }

    /// Builds the schema of an operation from its parameter metadata, the one
    /// description of its parameters.
    ///
    /// - Parameter operation: The operation type.
    /// - Returns: An object schema with one property for each parameter.
    static func schema<Definition: OperationDefinition>(of operation: Definition.Type) -> GenerationSchema {
        GenerationSchema(
            type: operation, description: operation.operationDescription,
            properties: operation.parameterMetadata.map(property(of:)))
    }

    /// Builds the schema property of one parameter.
    ///
    /// - Parameter parameter: The metadata of the parameter.
    /// - Returns: The property, optional when the parameter is not required.
    private static func property(of parameter: ParamMeta) -> GenerationSchema.Property {
        switch parameter.type {
        case .string:
            return property(of: parameter, as: String.self)
        case .integer:
            return property(of: parameter, as: Int.self)
        case .number:
            return property(of: parameter, as: Double.self)
        case .boolean:
            return property(of: parameter, as: Bool.self)
        case .object:
            return property(of: parameter, as: GeneratedContent.self)
        case .array(of: .string):
            return property(of: parameter, as: [String].self)
        case .array(of: .integer):
            return property(of: parameter, as: [Int].self)
        case .array(of: .number):
            return property(of: parameter, as: [Double].self)
        case .array(of: .boolean):
            return property(of: parameter, as: [Bool].self)
        case .array:
            return property(of: parameter, as: [GeneratedContent].self)
        }
    }

    /// Builds the schema property of one parameter of one value type.
    private static func property<Value: Generable>(
        of parameter: ParamMeta, as type: Value.Type
    ) -> GenerationSchema.Property {
        guard parameter.required else {
            return GenerationSchema.Property(name: parameter.name, description: parameter.description, type: Value?.self)
        }
        return GenerationSchema.Property(name: parameter.name, description: parameter.description, type: Value.self)
    }
}
