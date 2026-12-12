# Tools

This package ships one FoundationModels tool: the noun tool `code`.
`CodeContextTools.make(context:graph:)` makes it from one `CodeContext` and the
host's `codeContext` endpoint (`CodeContextGraph`) over that context, and the
host gives it to a `LanguageModelSession`:

```swift
import FoundationModels
import FoundationModelsCodeContext

let graph = try CodeContextGraph(context: context)
let tools = try CodeContextTools.make(context: context, graph: graph)
let session = LanguageModelSession(tools: tools, instructions: instructions)
```

`CodeContextTools.toolNames` gives the name of the tool, and
`CodeContextTools.operationNames` gives its op strings, with the name of the
tool as the key. The tool types stay internal, thus the host needs no other
import.

| Tool | Operations | What it does |
|---|---|---|
| `code` | 3 | Search the code chunks near a free-text query, search the symbols by name, and detect the projects of the workspace. |

`make` also takes `includesSchemaInInstructions`. It is `true` by default. Make
it `false` when the host gives the operations to the model in its own
instructions.

The tool of `make` also gives the group `code` of the one GraphQL namespace of
a host. A host finds it with `tool as? any GraphQLCatalogGroupProviding`
(FoundationModelsExtras), and it is `CodeContextGraph.catalogGroup` of the
`graph` that the host gave. `make` makes no endpoint of its own and has no
default for `graph`: the host's tunnel, its own group and the group of the tool
are one endpoint, with one schema, one gate schema, one set of marks and one
symbol catalog.

A host that mounts the tool under its noun with Multitool can make the same
tool with `CodeTool.make(context:)`, as an `OperationDescribing`. That tool
gives no group:

```swift
let code = try CodeTool.make(context: context)
builder.withOperationTool(noun: CodeTool.name, tool: code)
```

## What a model sees, and what GraphQL gives

Each operation states its exposure (FoundationModelsExtras
`docs/SHARED-SURFACES.md`, "The unified namespace", part 1). The three
operations of `code` have the exposure `.both`: a model calls them on the tool,
and each one is a field of the group `code` too. Each other operation of the
package has the exposure `.graphQL`: it is only a field of the group `code`,
as the section [The fields of the group `code`](#the-fields-of-the-group-code)
tells.

The field marks of the endpoint `codeContext` come from the field view of the
operations, the operations with the exposure `.graphQL` or `.both`, so the
rule gate reads the op string and the facts of each field.

## How to call an operation

The tool fuses its operations into one schema. The model selects an operation
with the `op` parameter. The other parameters of the call are the parameters of
that operation.

The `op` choices are the model form of each operation (`ModelOperationName` of
FoundationModelsExtras): the noun goes when it is the noun of the tool. The
declared op string, the snippet name and the singular `search symbol` select
the same operation.

| Declared op string | `op` choice | Snippet name | What it does |
|---|---|---|---|
| `search code` | `search` | `search` | Find the code chunks that are near a free-text query. |
| `search symbols` | `search symbols` | `searchSymbols` | Find the symbols whose name is near the query, with a fuzzy match. |
| `detect projects` | `detect projects` | `detectProjects` | Find the marker file of each language, for example `Package.swift`, and give one project for each language. |

A recoverable failure does not stop the turn of the model. The operation gives
a corrective message instead. Read the message, correct the call, and try
again.

## Pages

Each operation gives one page of its list, in the standard page shape of
FoundationModelsExtras (`ListPaging`): an object with `items`, `nextCursor`
while more items follow, and `total` when the list counts its items.
`search code` also gives `query`, and `indexingProgress` when the embedding
layer is not complete. `search code` gives no `total`, because its hits are the
top of the rank.

- `limit` is the most items of the page. The default is 10. Its alias is
  `first`.
- `cursor` is the `nextCursor` of the page before. Leave it out for the first
  page. Its alias is `after`.
- A cursor belongs to its list: the cursor of another query gives the code
  `INVALID_CURSOR`, and a `limit` below 1 gives `INVALID_PAGE_SIZE`. The answer
  is the shared answer of a coded error: an object with `code`, `message` and
  `correction`.

## The rules of a name

- An op string and a parameter name ignore the letter case, `_` and `-`. Thus
  `search symbols`, `SEARCH_SYMBOLS` and `search-symbols` all select the same
  operation.
- A noun matches in either number when no operation has the noun as given.
  Thus `search symbol` selects `search symbols`, and `detect project` selects
  `detect projects`.
- The verb and the noun can be in the two orders. Thus `symbols search` and
  `search symbols` select the same operation.
- The tool also accepts the verb aliases and the noun aliases of its tables
  below. Thus `find symbols` selects `search symbols`.
- Each parameter accepts the aliases of its row. `query` and `name` are
  aliases in `search symbols`, thus `name` also gives the query.
- Each line and each column is 1-based in the results: the first line is
  line 1, and the first column is column 1, as in a file reader, a compiler
  message and a traceback. The index and the language servers count from 0;
  the tool converts at its boundary.

## The parameters of `code`

| Op string | Parameter | Aliases | Necessary | What it is |
|---|---|---|---|---|
| `search code` | `query` | `text`, `q` | yes | The free text to search for. |
| `search code` | `topK` | `maxResults`, `k` | no (default 20) | The number of hits to rank, over all the pages. |
| `search code` | `limit` | `first` | no (default 10) | The most hits of the page. |
| `search code` | `cursor` | `after` | no (the first page) | The `nextCursor` of the page before. |
| `search symbols` | `query` | `name`, `symbol` | yes | The symbol name to search for. |
| `search symbols` | `kind` | `symbolKind`, `type` | no (all the kinds) | One of function, method, type or other. |
| `search symbols` | `maxResults` | `max` | no (default 50) | The maximum number of matches to rank, over all the pages. |
| `search symbols` | `limit` | `first` | no (default 10) | The most matches of the page. |
| `search symbols` | `cursor` | `after` | no (the first page) | The `nextCursor` of the page before. |
| `detect projects` | `limit` | `first` | no (default 10) | The most projects of the page. |
| `detect projects` | `cursor` | `after` | no (the first page) | The `nextCursor` of the page before. |

## The aliases of `code`

| Verb alias | Real verb |
|---|---|
| `find` | `search` |
| `scan` | `detect` |
| `discover` | `detect` |

| Noun alias | Real noun |
|---|---|
| `source` | `code` |
| `languages` | `projects` |

`symbol` and `project` are not noun aliases: the resolver gives the singular
and the plural of each noun, so `search symbol` selects `search symbols`.

## The fields of the group `code`

Each other operation of the package is a field of the group `code` of the
GraphQL namespace of a host, the `codeContext` endpoint. Each line and each
column of the endpoint starts at 1. A list comes in pages with `first` and
`after`. The model reaches the group with the `graphql` tool; a `runCode`
snippet with `tools.graphql(document)`.

| Operation | Field of the group `code` |
|---|---|
| `get symbol` | `symbol(name:) { items { name kind file { path } startLine endLine source } }` |
| `list symbol` | `symbols(path:)`, or `file(path:) { symbols }` |
| `get callgraph` | `symbol(name:) { items { callers(depth:) } }` for inbound, `callees(depth:)` for outbound |
| `get blastradius` | `blastRadius(paths:, symbol:, scope:, maxHops:)` |
| `grep code` | `grep(pattern:, languages:, glob:)` |
| `find duplicates` | `findDuplicates(path:, minSimilarity:, minChunkBytes:, maxPerChunk:)` |
| `query ast` | `queryAst(language:, query:, path:)` |
| `get definition` | `position(path:, line:, column:) { definition }`, or `definition(path:, line:, column:)` |
| `get type_definition` | `position(path:, line:, column:) { typeDefinition }` |
| `get hover` | `position(path:, line:, column:) { hover { text } }`, or `hover(path:, line:, column:)` |
| `get references` | `position(path:, line:, column:) { references(includeDeclaration:) }` |
| `get implementations` | `position(path:, line:, column:) { implementations }` |
| `get code_actions` | `position(path:, line:, column:) { codeActions(endLine:, endColumn:, only:) }` |
| `get rename_edits` | `position(path:, line:, column:) { renameEdits(newName:) }` |
| `get inbound_calls` | `position(path:, line:, column:) { callers }` |
| `search workspace_symbol` | `workspaceSymbols(query:)` |
| `get diagnostics` | `file(path:) { diagnostics(severity:) }` |
| `get status` | `status` |
| `get lsp_status` | `lspStatus` |
| `stop lsp` | the mutation `stopLsp` |
| `start lsp` | the mutation `startLsp` |
| `rebuild index` | the mutation `rebuildIndex(input: { layer: })` |

An operation and its field take the same parameters (rule 1 of the catalog
contract). The endpoint is strict and has no alias, so each argument of a field
is the name or an alias of a parameter of its operation:

- `file` has the alias `path`, and `character` has the alias `column`, as the
  place arguments of the endpoint are named.
- `get blastradius` takes `paths`, a list or one string (the aliases `file`, `path`,
  `filePath` and `filename`), `symbol`, `scope` and `maxHops`. `scope` is
  `working`, or a commit or a `<from>..<to>` range (the aliases `sha`, `ref`,
  `commit`, `revision` and `range` name the same parameter). `paths` and
  `scope` are the `paths` and the `scope` of the endpoint, and one rule reads
  them for the two.
- A path is read in one way on the two surfaces
  (`WorkspaceRoot.sessionPath(of:)`): relative to the session folder, or
  absolute in it. An empty path, an absolute path outside the folder and a
  relative path with `..` give `INVALID_PATH`. This holds for each operation
  that takes a file: the position operations, `list symbol`, `get code_actions`,
  `get diagnostics` with the scope `file`, `query ast`, `find duplicates` and
  `get blastradius`. The same holds for a path inside another parameter: the
  file of a `get callgraph` locator (`<file>:<line>:<column>`) and the glob of
  `grep code` (`glob` of the field `grep`), also each glob of `paths` and of
  the scope `file`.
- A bare text for a list parameter is a list of one, as a GraphQL list argument
  takes one value: `paths` of `get blastradius`, `languages` of `grep code` and
  `only` of `get code_actions`. The operation decodes it
  (`ToolListParameter.strings(in:forProperty:)`), thus each `OperationTool`
  that hosts the operation takes both shapes through `perform`. `call`
  refuses these operations as GraphQL only, whatever the payload, so the
  decoding is covered through `perform` and the direct `init(_:)`.
- A count that the model sends (`maxResults`, `first`, `topK`, `maxPerChunk`)
  must be 1 or more, else the answer is `INVALID_PAGE_SIZE`, before the count
  reaches the engine. The check is `CodeContextGraphPaging.requireCount(_:)`,
  and the endpoint makes the same check for each count that is a size or a
  cap: `first`, `maxResults` of `searchSymbols`, `topK` and `maxPerChunk`.
  `depth` and `maxHops` are not caps of a list: the engine clamps them.
- `first` and `maxResults` of `find duplicates` count pairs of near copies,
  each pair one time (`FindDuplicatesOperation.pairs(of:)`), as `first` of the
  field `findDuplicates` does. The tool groups the kept pairs by their source
  chunk.
- `search code` takes `topK`, `search symbols` takes `filter`, `kind` and
  `maxResults`, and `find duplicates` takes `file` (alias `path`),
  `minSimilarity`, `minChunkBytes` and `maxPerChunk`, as their fields do.
- `get code_actions` takes `line` and `column` (the aliases of `startLine` and
  `startCharacter`) and `only`, and `get diagnostics` takes `severity`.
- A list that the endpoint gives in pages has a `limit` in its operation: `first`
  is an alias of `limit` and of `maxResults`. The page cursor `after` is only a
  parameter of the operations that give pages (`cursor`).

The three operations of `code` are fields too: `search code` is
`searchCode(query:, topK:)`, `search symbols` is the standard search
`search(query:, filter:, kind:, maxResults:)` (the root field `searchSymbols`),
and `detect projects` is `projects(first:, after:)`.
