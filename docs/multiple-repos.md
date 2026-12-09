# Many repositories: `CodeContextManager`

For a workspace that holds more than one repository, `CodeContextManager`
owns one `CodeContext` for each open root. It makes sure that open roots do
not overlap, and it adds workspace-wide fan-out queries. Each result shows
the root that made it.

[`Examples/ManagerExample`](../Examples/ManagerExample) is the full,
compile-verified program:

```swift
import FoundationModelsCodeContext

// `embedder` is the same `PooledEmbedding` used for a single `CodeContext`.
// Each repository that the manager opens shares it. `selection` is your
// `SelectionFactory`: the model that picks and orders the `searchCode` hits.
// `hostFolderWatcher` is the one `FolderWatcher` of your process: the manager
// gives it to each context that it opens. Give `eventSource: nil` for no watch.
let manager = await CodeContextManager(
    embedder: embedder,
    selection: selection,
    eventSource: FSEventsFileEventSource(watcher: hostFolderWatcher)
)

let roots = try RootDiscovery.discoverRoots(under: URL(filePath: "/path/to/workspace"))
for root in roots {
    _ = try await manager.context(for: root)   // opens (and starts) each repo
}

// Lazy routing: find the open root that contains an arbitrary file. If no
// open root contains it, the manager tries to discover and open the git
// repository around it. Returns nil if that is not possible.
let owner = try await manager.context(containing: someFile)

// Fan out the retrieval across each open root; each hit is root-qualified with
// `Rooted`. The selection model runs one time for this search, over the merged
// candidates of all roots, and the hits come back in its order. An error of the
// model is the error of the call. Scores are normalized for each root, so do not
// compare `hit.value.hit.score` across two different `hit.root`s.
let (hits, failures) = try await manager.searchCode(query: "retry with backoff")
for hit in hits {
    print(hit.root.path, hit.value.filePath, hit.value.hit.score)
}

await manager.shutdown()
```
