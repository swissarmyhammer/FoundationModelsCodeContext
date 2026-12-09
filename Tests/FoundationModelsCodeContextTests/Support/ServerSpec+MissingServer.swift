@testable import FoundationModelsCodeContext

extension ServerSpec {
    /// The installer tool of a missing server. `ServerInstaller` runs an installer only when its
    /// tool is on the PATH, and `true` is on the PATH of each machine. The fake runner of a test
    /// does not run it.
    static let alwaysPresentInstallerTool = "true"

    /// Makes the spec of a server whose binary is on no search path, with an installer whose
    /// tool is `alwaysPresentInstallerTool`.
    ///
    /// A test that runs the install path gives a `command` that is unique to it, so that the
    /// install attempts and the log records of parallel tests do not match.
    /// - Parameters:
    ///   - command: The command of the missing server.
    ///   - languageIDs: The language IDs of the server.
    ///   - installerArguments: The arguments of the installer tool.
    /// - Returns: The spec.
    static func missingServer(
        command: String,
        languageIDs: [String] = ["fake"],
        installerArguments: [String] = []
    ) -> ServerSpec {
        ServerSpec(
            command: command,
            languageIDs: languageIDs,
            installHint: "install \(command) by hand",
            installer: InstallSpec(tool: alwaysPresentInstallerTool, arguments: installerArguments)
        )
    }
}
