import Foundation
import InMemoryLogging
import Logging
import Testing

@testable import FoundationModelsCodeContext

/// The log records that the package writes in this test process.
///
/// This is a local copy of `CapturedLogRecords` in the unit target
/// (`Tests/FoundationModelsCodeContextTests/Support/CapturedLogRecords.swift`). A
/// SwiftPM test target cannot import the test target of an other package, so
/// the helper is restated here. Keep this copy in step with its original.
///
/// `LoggingSystem.bootstrap(_:)` can run one time for each process. The first
/// read of `handler` runs it, with a factory that gives each logger a copy of
/// one `InMemoryLogHandler`. The copies share one store, so `entries` holds
/// the records of each logger. The factory writes the label of the logger in
/// the metadata of its copy, because an entry does not keep the label.
internal enum CapturedLogRecords {
    /// The metadata key that holds the label of the logger that wrote a record.
    internal static let loggerLabelKey = "test.logger_label"

    /// The handler that the bootstrapped factory copies.
    internal static let handler: InMemoryLogHandler = {
        let handler = InMemoryLogHandler()
        LoggingSystem.bootstrap { label in
            var copy = handler
            copy.logLevel = .trace
            copy[metadataKey: CapturedLogRecords.loggerLabelKey] = .string(label)
            return copy
        }
        return handler
    }()

    /// Every record written since the bootstrap, oldest first.
    internal static var entries: [InMemoryLogHandler.Entry] {
        handler.entries
    }

    /// The records whose message, metadata or error holds `text`.
    /// - Parameter text: The text to look for.
    /// - Returns: The records that hold `text`.
    internal static func entries(holding text: String) -> [InMemoryLogHandler.Entry] {
        entries.filter { entry in
            entry.message.description.contains(text)
                || entry.metadata.values.contains { $0.description.contains(text) }
                || entry.error.map { String(reflecting: $0).contains(text) } == true
        }
    }

    /// The records whose metadata holds each key and value of `metadata`.
    /// - Parameter metadata: The keys and values to look for.
    /// - Returns: The records that hold all of `metadata`.
    internal static func entries(matching metadata: [String: String]) -> [InMemoryLogHandler.Entry] {
        entries.filter { entry in
            metadata.allSatisfy { key, value in entry.metadata[key]?.description == value }
        }
    }
}
