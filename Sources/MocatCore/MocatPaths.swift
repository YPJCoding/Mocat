import Foundation

public struct MocatPaths: Equatable, Sendable {
    /// Root-owned system directory for the TUN runner and its verified `mihomo` copy.
    /// Lives outside the user's home directory so non-root processes cannot swap binaries.
    public static let systemCoreDirectory = "/Library/Application Support/Mocat/core"
    public static let systemTunRunnerPath = "\(systemCoreDirectory)/mocat-tun-runner"
    public static let systemTunMihomoPath = "\(systemCoreDirectory)/mihomo"

    public let rootDirectory: URL

    public init(rootDirectory: URL? = nil) {
        if let rootDirectory {
            self.rootDirectory = rootDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
            self.rootDirectory = appSupport.appendingPathComponent("io.github.ypjcoding.mocat", isDirectory: true)
        }
    }

    public var profilesDirectory: URL {
        rootDirectory.appendingPathComponent("profiles", isDirectory: true)
    }

    public var runtimeDirectory: URL {
        rootDirectory.appendingPathComponent("runtime", isDirectory: true)
    }

    public var activeRuntimeConfigURL: URL {
        runtimeDirectory.appendingPathComponent("active-config.yaml")
    }

    public var managedBinDirectory: URL {
        rootDirectory.appendingPathComponent("bin", isDirectory: true)
    }

    public var managedMihomoPath: String {
        managedBinDirectory.appendingPathComponent("mihomo").path
    }

    public func profileFileURL(id: UUID) -> URL {
        profilesDirectory.appendingPathComponent("\(id.uuidString).yaml")
    }

    public func ensureDirectoriesExist(fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: profilesDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: runtimeDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: managedBinDirectory, withIntermediateDirectories: true)
    }
}
