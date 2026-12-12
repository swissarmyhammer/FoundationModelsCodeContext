import FoundationModelsExtras
import Graphiti

/// The one page shape of the code graph of the `codeContext` endpoint.
///
/// Each field of the graph that gives a list in pages gives a
/// `<Item>Page { items nextCursor total }` and takes `first` (the default is
/// `ListPaging.defaultSize`, 10) and `after`. `total` is the count of the
/// whole list when the count is free, and null for a ranked top-K list (see
/// ``uncountedPage(of:id:first:after:list:)``). The page of an item type that
/// a field with a `filter` gives also has `unknownKeys`
/// (``filteredPageType(of:named:)``). The page, the cursor and the
/// errors are the ones of `ListPaging` of FoundationModelsExtras: a size below
/// 1 gives `INVALID_PAGE_SIZE`, and a text that is not a cursor of the list
/// gives `INVALID_CURSOR`. Each cursor belongs to its list: each paged field
/// gives its own `PageList`, named for the field and holding each argument
/// that changes the set or the order of its items, so a cursor of one list
/// gives `INVALID_CURSOR` in another. Each new page of the graph uses these
/// helpers, and writes no page type, argument or cursor of its own.
enum CodeContextGraphPaging {
    /// A type of the schema of the `codeContext` endpoint.
    typealias SchemaType = TypeComponent<CodeContextGraphResolver, CodeContextGraphContext>

    /// The description of the `items` field of each page type.
    private static let itemsDescription = "The items of the page, in the order of the list."

    /// The description of the `nextCursor` field of each page type.
    private static let nextCursorDescription =
        "The cursor of the next page, for the argument after. Null on the last page."

    /// The description of the `total` field of each page type.
    private static let totalDescription =
        "The count of the items of the whole list, when the list can count them with no extra read. Null when it "
        + "cannot, as for a ranked top-K list."

    /// Gives the `<Item>Page` type of an item type.
    ///
    /// - Parameters:
    ///   - itemType: The Swift type of an item.
    ///   - itemTypeName: The GraphQL name of the item type, for example
    ///     `Symbol`.
    /// - Returns: The page type, for example `SymbolPage`.
    static func pageType<Item: Sendable>(of itemType: Item.Type, named itemTypeName: String) -> SchemaType {
        Type(Page<Item>.self, as: GraphQLPage.typeName(itemType: itemTypeName)) {
            Field(GraphQLPage.itemsField, at: \.items).description(itemsDescription)
            Field(GraphQLPage.nextCursorField, at: \.nextCursor).description(nextCursorDescription)
            Field(GraphQLPage.totalField, at: \.total).description(totalDescription)
        }
        .description("One page of a list of \(itemTypeName) items.")
    }

    /// Gives the `<Item>Page` type of an item type that a field with a
    /// `filter` gives: the page of ``pageType(of:named:)`` with
    /// `unknownKeys`, the shared page of FoundationModelsExtras.
    ///
    /// - Parameters:
    ///   - itemType: The Swift type of an item.
    ///   - itemTypeName: The GraphQL name of the item type, for example
    ///     `Symbol`.
    /// - Returns: The page type, for example `SymbolPage`.
    static func filteredPageType<Item: Sendable>(of itemType: Item.Type, named itemTypeName: String) -> SchemaType {
        GraphQLPage.objectType(of: itemType, itemType: itemTypeName)
    }

    /// Gives the argument `first` of a field that gives a page, with the
    /// default size.
    ///
    /// - Parameter keyPath: The key path of the size in the arguments.
    /// - Returns: The argument.
    static func firstArgument<Arguments: Decodable>(
        _ keyPath: KeyPath<Arguments, Int?>
    ) -> ArgumentComponent<Arguments> {
        Argument(GraphQLPage.firstArgument, at: keyPath).defaultValue(ListPaging.defaultSize)
            .description(ListPaging.firstText)
    }

    /// Gives the argument `after` of a field that gives a page.
    ///
    /// - Parameter keyPath: The key path of the cursor in the arguments.
    /// - Returns: The argument.
    static func afterArgument<Arguments: Decodable>(
        _ keyPath: KeyPath<Arguments, String?>
    ) -> ArgumentComponent<Arguments> {
        Argument(GraphQLPage.afterArgument, at: keyPath).description(ListPaging.afterText)
    }

    /// Cuts one page from a list in the order that the engine gives it.
    ///
    /// The cursor names the id of the last item of the page before, thus the
    /// list must give each item its own id.
    ///
    /// - Parameters:
    ///   - items: The whole list, in the order of the engine.
    ///   - id: Gives the id of an item.
    ///   - first: The size of the page, or `nil` for the default size.
    ///   - after: The cursor of the page before, or `nil` for the first page.
    ///   - list: The identity of the list: the name of the field and each
    ///     argument that changes the set or the order of its items.
    /// - Returns: The page.
    /// - Throws: `PageError.pageSizeBelowOne` for a size below 1, and
    ///   `PageError.invalidCursor` for a text that is not a cursor of the
    ///   list, a cursor of another list among them.
    static func page<Item: Sendable>(
        of items: [Item], id: (Item) -> String, first: Int?, after: String?, list: PageList
    ) throws(PageError) -> Page<Item> {
        try ListPaging.page(
            of: items, id: id, order: nil, request: PageArguments(first: first, after: after).request(), list: list)
    }

    /// Cuts one page from a ranked top-K list, whose count is not the count
    /// of each match: the page of ``page(of:id:first:after:list:)`` with a
    /// null `total`.
    ///
    /// - Parameters:
    ///   - items: The top-K list, the best item first.
    ///   - id: Gives the id of an item.
    ///   - first: The size of the page, or `nil` for the default size.
    ///   - after: The cursor of the page before, or `nil` for the first page.
    ///   - list: The identity of the list.
    /// - Returns: The page, with no `total`.
    /// - Throws: `PageError.pageSizeBelowOne` for a size below 1, and
    ///   `PageError.invalidCursor` for a text that is not a cursor of the
    ///   list.
    static func uncountedPage<Item: Sendable>(
        of items: [Item], id: (Item) -> String, first: Int?, after: String?, list: PageList
    ) throws(PageError) -> Page<Item> {
        let counted = try page(of: items, id: id, first: first, after: after, list: list)
        let cursors = counted.items.map { item in PageCursor(id: id(item), orderValue: nil, list: list.key).text }
        return Page(items: counted.items, nextCursor: counted.nextCursor, cursors: cursors)
    }

    /// Checks a count that a caller sent, before the count reaches a
    /// `prefix`, a top-K or a cap: the page size of a list, `maxResults`,
    /// `topK` and `maxPerChunk`, on the endpoint and in each tool operation.
    /// The check is the check of the page size, so that one count below 1
    /// gives one code (`INVALID_PAGE_SIZE`) on each surface.
    ///
    /// - Parameter count: The count that the caller sent, or `nil` when the
    ///   caller left it out.
    /// - Throws: `PageError.pageSizeBelowOne` for a count below 1.
    static func requireCount(_ count: Int?) throws(PageError) {
        guard count.map({ count in count >= 1 }) ?? true else {
            throw .pageSizeBelowOne
        }
    }
}
