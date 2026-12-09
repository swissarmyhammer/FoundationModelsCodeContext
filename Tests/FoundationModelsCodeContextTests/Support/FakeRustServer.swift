import Foundation

@testable import FoundationModelsCodeContext

/// A Rust language server that runs on each machine: a Cargo manifest makes
/// the workspace a Rust project, a fake binary satisfies the binary lookup of
/// `LSPDaemon.start()`, and the fake connection factory of the test serves
/// the server. The real project detection and the real Rust spec stay in use.
enum FakeRustServer {
    /// The command of the server that a Cargo manifest gets.
    static let command = "rust-analyzer"

    /// The pid that each fake server process reports.
    static let pid: Int32 = 1

    /// The status of the server while it runs on the fake connection.
    static let running = ServerStatus(command: command, state: .running(pid: pid))

    /// The file permissions of the fake server binary: the owner can read, write and run it,
    /// and all other users can read and run it.
    private static let executablePermissions = 0o755

    /// Writes a Cargo manifest into `root`. The manifest is a project marker, thus `start()`
    /// manages one server for it.
    /// - Parameter root: The workspace root to write the manifest into.
    private static func writeProjectMarker(in root: URL) throws {
        try write("[package]\nname = \"fixture\"", to: "Cargo.toml", in: root)
    }

    /// Writes an executable file with the name of the server into `directory`.
    ///
    /// `LSPDaemon.start()` looks for the binary of the server before it calls the connection
    /// factory. This file makes that lookup succeed on each machine, also when the real server
    /// is not installed. The fake connection factory does not run the file.
    /// - Parameter directory: The directory to write the file into.
    private static func writeBinary(in directory: URL) throws {
        try write("#!/bin/sh\n", to: command, in: directory)
        try FileManager.default.setAttributes(
            [.posixPermissions: executablePermissions],
            ofItemAtPath: directory.appendingPathComponent(command).path
        )
    }

    /// Writes the whole fixture of the server: the project marker into `root`
    /// and the fake binary into `binaryDirectory`.
    ///
    /// - Parameters:
    ///   - root: The workspace root to write the manifest into.
    ///   - binaryDirectory: The directory to write the fake binary into.
    static func writeWorkspace(root: URL, binaryDirectory: URL) throws {
        try writeProjectMarker(in: root)
        try writeBinary(in: binaryDirectory)
    }

    /// Gives the server specs that project detection gives, but each installer of a spec has
    /// `directory` as its only extra search directory.
    ///
    /// Only the place where the binary lookup finds the binary changes. The lookup finds the
    /// fake binary, thus no installer runs for a detected server.
    /// - Parameter directory: The directory that holds the fake binary of each server.
    /// - Returns: The spec mapping that the context gives to its supervisor.
    static func serverSpecs(searching directory: URL) -> ServerSpecsForProjects {
        { projects in
            ProjectDetection.serverSpecs(for: projects).map { spec in
                ServerSpec(
                    command: spec.command,
                    arguments: spec.arguments,
                    languageIDs: spec.languageIDs,
                    startupTimeout: spec.startupTimeout,
                    healthCheckInterval: spec.healthCheckInterval,
                    installHint: spec.installHint,
                    installer: spec.installer.map { installer in
                        ServerSpec.InstallSpec(
                            tool: installer.tool,
                            arguments: installer.arguments,
                            extraSearchDirectories: [directory.path]
                        )
                    }
                )
            }
        }
    }
}
