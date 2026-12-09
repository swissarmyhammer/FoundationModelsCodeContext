// swift-tools-version: 6.1
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

// SwiftPM manifest for the live `sourcekit-lsp` integration suite.
//
// Why this is a package of its own: `swift test` at the repository root must
// run the unit tests and only the unit tests, and it must do that by
// structure, not by convention. SwiftPM has no manifest-level way to hold a
// target out of the default run, and an environment-variable gate makes a
// green run that measured nothing look the same as a green run that measured
// everything. The root manifest does not name this package, so the root's
// `swift test` cannot reach it. Nothing here reads the environment for
// selection, and nothing may start to do so. The one `.enabled(if:)` trait in
// this suite reads machine capability (`sourcekit-lsp` on `$PATH`), not a
// selection variable.
//
// The two commands are:
//
//     swift test                                   # unit tests
//     swift test --package-path IntegrationTests   # this suite
//
// The compile coupling this package owes CI: the root build does not compile
// these files at all, so CI must run
// `swift build --package-path IntegrationTests --build-tests` on every run.
// A build of this package is cheap; only the run is slow. Do not drop that
// step. `.github/workflows/ci.yml` carries it in the unit job.

// The helper host executable of the hard-kill tests. Its name is also the name
// of its module and of its folder under `Sources/`.
let hostHelperName = "LanguageServerHost"

let package = Package(
    name: "FoundationModelsCodeContextIntegrationTests",
    // Commit to macOS 27, exactly as `../Package.swift` does; a lower floor
    // here would not resolve against it.
    platforms: [
        .macOS("27.0")
    ],
    dependencies: [
        .package(path: ".."),
        // The logging content test reads the log records of the code under
        // test from an `InMemoryLogHandler`. Use the same version floor as
        // `../Package.swift`.
        .package(url: "https://github.com/apple/swift-log.git", from: "1.15.1"),
        // The LSP request metrics test reads the recorded values of the code
        // under test from a `TestMetrics` factory. Use the same version floor
        // as `../Package.swift`.
        .package(url: "https://github.com/apple/swift-metrics.git", from: "2.11.0"),
        // The LSP request span test reads the finished spans of the code
        // under test from an explicit `InMemoryTracer`. Use the same version
        // floor as `../Package.swift`.
        .package(url: "https://github.com/apple/swift-distributed-tracing.git", from: "1.4.1"),
        // The grepCode scale benchmark writes the chunk rows of its synthetic
        // tree directly into the store. Use the same version floor as
        // `../Package.swift`.
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
        // The test embedder conforms to `PooledEmbedding` of
        // FoundationModelsExtras. Use the same URL and the same branch as
        // `../Package.swift`, thus SwiftPM resolves one copy.
        .package(url: "git@github.com:swissarmyhammer/FoundationModelsExtras.git", branch: "main"),
        // The real FSEvents watcher test gives its own `FolderWatcher` to
        // `FSEventsFileEventSource`, and waits until the watcher proves the
        // root live. The one-watcher test reads
        // `FolderWatcher.liveSystemWatcherCount` around a context and a
        // manager that get a host watcher. Use the same URL and the same branch as
        // `../Package.swift`, thus SwiftPM resolves one copy.
        .package(url: "git@github.com:swissarmyhammer/FolderWatch.git", branch: "main"),
    ],
    targets: [
        // A host process that starts one language server through the real
        // connection and waits. The hard-kill tests kill it with `SIGKILL` and
        // count what stays of the server. It uses `@testable import` for the
        // internal connection, so debug builds only, as the test target.
        .executableTarget(
            name: hostHelperName,
            dependencies: [
                .product(name: "FoundationModelsCodeContext", package: "FoundationModelsCodeContext")
            ],
            path: "Sources/\(hostHelperName)"
        ),
        // The live language server suites, and the tests that start a real
        // scripted language server subprocess. It uses
        // `@testable import` for the root module's internal connection
        // plumbing, so debug builds only — which is what `swift test` does.
        .testTarget(
            name: "FoundationModelsCodeContextIntegrationTests",
            dependencies: [
                // The dependency makes SwiftPM build the helper next to the test bundle, and lets
                // the tests use its `HostConfiguration`.
                .target(name: hostHelperName),
                .product(name: "FoundationModelsCodeContext", package: "FoundationModelsCodeContext"),
                // `ScriptedLSPServer` writes the script file of the scripted language server
                // through the same helper as the unit tests of `../Package.swift`. The process
                // group tests check a process with its `processExists(_:)`.
                .product(name: "ScriptedLSPServerSupport", package: "FoundationModelsCodeContext"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "InMemoryLogging", package: "swift-log"),
                .product(name: "MetricsTestKit", package: "swift-metrics"),
                .product(name: "Tracing", package: "swift-distributed-tracing"),
                .product(name: "InMemoryTracing", package: "swift-distributed-tracing"),
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "FoundationModelsExtras", package: "FoundationModelsExtras"),
                .product(name: "FolderWatch", package: "FolderWatch"),
            ],
            path: "Tests/FoundationModelsCodeContextIntegrationTests"
        ),
    ]
)
