import Foundation

/// Grants TUN capability by installing `mocat-tun-runner` (root:wheel 4755) and a root-owned copy
/// of `mihomo` (root:wheel 0755) into `/Library/Application Support/Mocat/core/`.
///
/// Because the directory and both binaries are root-owned and non-writable by desktop users,
/// `mocat-tun-runner` hardcodes the `mihomo` path and clears the environment — closing the
/// user-writable binary / TOCTOU privilege-escalation vectors while still keeping zero
/// persistent background daemons.
public struct TunPrivilegeManager: Sendable {
    private let coreDirectory: String
    private let runnerPath: String
    private let mihomoPath: String

    public init(
        coreDirectory: String = MocatPaths.systemCoreDirectory,
        runnerPath: String = MocatPaths.systemTunRunnerPath,
        mihomoPath: String = MocatPaths.systemTunMihomoPath
    ) {
        self.coreDirectory = coreDirectory
        self.runnerPath = runnerPath
        self.mihomoPath = mihomoPath
    }

    public static func bundledRunnerPath(bundle: Bundle = .main) -> String? {
        let candidate = bundle.bundleURL
            .appendingPathComponent("Contents/Helpers/mocat-tun-runner")
            .path
        return FileManager.default.isExecutableFile(atPath: candidate) ? candidate : nil
    }

    public func isAuthorized(fileManager: FileManager = .default) -> Bool {
        guard isRootOwnedStrict(path: coreDirectory, requireSetuid: false, fileManager: fileManager),
              isRootOwnedStrict(path: runnerPath, requireSetuid: true, fileManager: fileManager),
              isRootOwnedStrict(path: mihomoPath, requireSetuid: false, fileManager: fileManager) else {
            return false
        }
        return fileManager.isExecutableFile(atPath: runnerPath)
            && fileManager.isExecutableFile(atPath: mihomoPath)
    }

    public func authorize(sourceBinaryPath: String) async throws {
        guard FileManager.default.isExecutableFile(atPath: sourceBinaryPath) else {
            throw MocatError.binaryNotFound
        }
        guard let bundledRunner = Self.bundledRunnerPath() else {
            throw MocatError.commandFailed("mocat-tun-runner helper is missing from the app bundle.")
        }

        let script = Self.authorizeShellScript(
            bundledRunnerPath: bundledRunner,
            mihomoBinaryPath: sourceBinaryPath,
            targetCoreDirectory: coreDirectory,
            targetRunnerPath: runnerPath,
            targetMihomoPath: mihomoPath
        )
        try await runPrivilegedShellScript(script)
    }

    public func revoke() async throws {
        let script = "/bin/rm -rf \(Self.shellQuote(coreDirectory))"
        try await runPrivilegedShellScript(script)
    }

    // MARK: - Helpers

    public static func authorizeShellScript(
        bundledRunnerPath: String,
        mihomoBinaryPath: String,
        targetCoreDirectory: String = MocatPaths.systemCoreDirectory,
        targetRunnerPath: String = MocatPaths.systemTunRunnerPath,
        targetMihomoPath: String = MocatPaths.systemTunMihomoPath
    ) -> String {
        let parentDir = (targetCoreDirectory as NSString).deletingLastPathComponent
        let tmpRunner = "\(targetRunnerPath).tmp"
        let tmpMihomo = "\(targetMihomoPath).tmp"
        return [
            "/bin/mkdir -p \(shellQuote(targetCoreDirectory))",
            "/usr/sbin/chown root:wheel \(shellQuote(parentDir)) \(shellQuote(targetCoreDirectory))",
            "/bin/chmod 755 \(shellQuote(parentDir)) \(shellQuote(targetCoreDirectory))",
            "/bin/cp -f \(shellQuote(mihomoBinaryPath)) \(shellQuote(tmpMihomo))",
            "/usr/sbin/chown root:wheel \(shellQuote(tmpMihomo))",
            "/bin/chmod 755 \(shellQuote(tmpMihomo))",
            "/bin/mv -f \(shellQuote(tmpMihomo)) \(shellQuote(targetMihomoPath))",
            "/bin/cp -f \(shellQuote(bundledRunnerPath)) \(shellQuote(tmpRunner))",
            "/usr/sbin/chown root:wheel \(shellQuote(tmpRunner))",
            "/bin/chmod 4755 \(shellQuote(tmpRunner))",
            "/bin/mv -f \(shellQuote(tmpRunner)) \(shellQuote(targetRunnerPath))",
        ].joined(separator: " && ")
    }

    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    private func isRootOwnedStrict(path: String, requireSetuid: Bool, fileManager: FileManager) -> Bool {
        guard let attrs = try? fileManager.attributesOfItem(atPath: path),
              let uid = (attrs[.ownerAccountID] as? NSNumber)?.uint32Value,
              let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue else {
            return false
        }
        guard uid == 0, (perms & 0o022) == 0 else { return false }
        return requireSetuid ? ((perms & 0o4000) != 0) : true
    }

    private func runPrivilegedShellScript(_ shellScript: String) async throws {
        let escaped = shellScript
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let appleScript = "do shell script \"\(escaped)\" with administrator privileges"
        let result = try await CommandRunner.runAsync("/usr/bin/osascript", ["-e", appleScript])
        if result.status != 0 {
            if result.output.localizedCaseInsensitiveContains("User canceled") || result.output.contains("-128") {
                throw MocatError.cancelled
            }
            throw MocatError.commandFailed(result.output.isEmpty ? "Administrator authorization failed." : result.output)
        }
    }
}
