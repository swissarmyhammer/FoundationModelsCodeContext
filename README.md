# FoundationModelsCodeContext

[![CI](https://github.com/swissarmyhammer/FoundationModelsCodeContext/actions/workflows/ci.yml/badge.svg)](https://github.com/swissarmyhammer/FoundationModelsCodeContext/actions/workflows/ci.yml)

In-process code intelligence for Swift: one actor that indexes a repository,
controls its language servers, and answers questions about the code.

`CodeContext` opens a repository and indexes it with tree-sitter (Swift,
Rust, Python, TypeScript, Go, and ten more languages). It embeds code chunks
for semantic search, monitors file changes, and starts real LSP daemons —
all in your process, with no server, CLI, or IPC. Each operation returns an
`Encodable & Sendable` value. The package also ships the FoundationModels
noun tool `code`, so an in-process agent can search the code, and the
`codeContext` GraphQL endpoint (the group `code`) for each other operation.

```swift
import FoundationModels
import FoundationModelsCodeContext
import FoundationModelsRanker

// `embedder` is your embedding model: any value that conforms to
// `PooledEmbedding`, the embedding protocol of FoundationModelsExtras.
// `selection` is your selection model: a `SelectionFactory` that returns a
// `SelectionConfig` (FoundationModelsRanker) over any FoundationModels
// `LanguageModel`. It is required.
// `hostFolderWatcher` is the one `FolderWatcher` (FolderWatch) of your
// process. The event source is required: give `nil` for no watch.
// `autoInstall` is required too: the person's setting of whether a start of
// the language servers installs a missing one.
let context = try await CodeContext(
    rootDirectory: URL(fileURLWithPath: "/path/to/repo", isDirectory: true),
    embedder: embedder,
    selection: { _ in SelectionConfig(model: SystemLanguageModel.default) },
    autoInstall: LspAutoInstall(isEnabled: personInstallsLanguageServers),
    eventSource: FSEventsFileEventSource(watcher: hostFolderWatcher)
)
try await context.start()  // monitor files, start LSP servers, start the index in the background
await context.waitForFirstIndexPass()  // optional: wait for the complete first index pass

let symbols = try await context.searchSymbol(query: "parseConfig")
let hits = try await context.searchCode(query: "retry with backoff")

await context.stop()
```

`start()` returns before the index is complete. The first index pass runs in
the background. While it runs, the symbol operations and the language-server
operations answer from the partial index, and `indexStatus()` shows how much
of the index is complete. `await context.waitForFirstIndexPass()` waits for
the complete first pass.

Call `await context.stop()` before your process exits. With
`CodeContextManager`, call `await manager.shutdown()`. Each language server
runs in its own process group, and `stop()` stops each server and each process
that a server started. The package installs no exit hook: a host that exits
with no `stop()` can leave language server processes that run.

`searchCode` retrieves candidates with the hybrid ranking, and then the
selection model picks and orders them. You choose the model: this package
ships none, and `CodeContext` cannot be made without a `selection`. There is
no `nil`, no default model and no fallback to retrieval alone. The package
applies the factory one time for each search, with the ids of the candidates.
Each hit keeps its retrieval score and signals, and the hits come back in the
order of the model. An error of the selection model is the error of
`searchCode`. A `CodeContextManager` runs the model one time for each
`searchCode`, over the merged candidates of all its roots.

The watch of the files uses the one `FolderWatcher` of your process. This
package makes no `FolderWatcher`, because each watcher has its own FSEvents
stream. Your app makes one, and gives `FSEventsFileEventSource(watcher:)` to
each `CodeContext` or `CodeContextManager`. The `eventSource` argument has no
default: give `nil` to turn the watch off, and a change gets into the index
only at a later `rebuildIndex(layer:)` or `start()`.

`embedder: nil` turns the embedding layer off. Then there is no semantic
search: `searchCode` and `findDuplicates` throw
`CodeContextError.embeddingDisabled`, and `indexStatus().isEmbeddingEnabled`
is `false`. The other operations stay available.

Above the indexed layer, `CodeContext` gives live LSP operations —
`definition`, `hover`, `references`, `renameEdits`, and `codeActions` — and
an `@Observable` `CodeContextState` (server status, index progress,
diagnostics) that SwiftUI views can bind to. When a language server binary
is missing, `CodeContext` installs it when the person's `autoInstall`
setting, which the host states, is on. A failed
installation is recorded per user in
`~/Library/Caches/FoundationModelsCodeContext/install-failures.json` and is
not tried again for 24 hours; delete that file to try again now. See
[docs/language-servers.md](docs/language-servers.md).

## Tools

`CodeContextTools.make(context:graph:)` gives the one FoundationModels tool of
a `CodeContext`, the noun tool `code`, with its three operations: `search code`,
`search symbols` and `detect projects`. The host makes the one `codeContext`
endpoint of the session (`CodeContextGraph`) and gives it, so the group `code`
of the tool is that endpoint. Give the tool to a `LanguageModelSession`:

```swift
import FoundationModels
import FoundationModelsCodeContext

let graph = try CodeContextGraph(context: context)
let tools = try CodeContextTools.make(context: context, graph: graph)
let session = LanguageModelSession(tools: tools, instructions: instructions)
```

The tool fuses its operations into one schema. The model selects an operation
with the `op` parameter, for example `search symbols`. Each other operation of
the package is GraphQL only, a field of the group `code` that the tool also
gives to a host. `CodeContextTools.toolNames` gives the name of the tool, and
`CodeContextTools.operationNames` gives its op strings. For each operation,
each parameter, each alias and each field of the group, see
[docs/tools.md](docs/tools.md).

## Install

Add the package to your `Package.swift` dependencies (macOS 27 is
necessary):

```swift
.package(url: "https://github.com/swissarmyhammer/FoundationModelsCodeContext", branch: "main")
```

## Documentation

- [Examples/CodeContextExample](Examples/CodeContextExample) — the full,
  compile-verified program for one repository.
- [docs/tools.md](docs/tools.md) — the `code` tool, with each operation, each
  parameter and each alias, and the field of the group `code` of each other
  operation.
- [docs/multiple-repos.md](docs/multiple-repos.md) — `CodeContextManager`
  for a workspace with many repositories.
- [docs/language-servers.md](docs/language-servers.md) — the server table
  and the auto-install controls.
- [plan.md](plan.md) — design and porting notes.

Hybrid search ranking (BM25 + trigram + cosine, fused with RRF) comes from
[FoundationModelsRanker](https://github.com/swissarmyhammer/FoundationModelsRanker).
Your app supplies the embedding model through `PooledEmbedding`, the embedding
protocol of
[FoundationModelsExtras](https://github.com/swissarmyhammer/FoundationModelsExtras).
This package has no embedding model of its own. The same value also works with
the `Searcher` of FoundationModelsRanker. Your app also supplies the selection
model, as a `SelectionFactory` over a FoundationModels `LanguageModel`, the same
way as FoundationModelsMultitool does. This package has no language model of
its own.
