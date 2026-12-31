import CryptoKit
import Foundation

public struct MihomoInstaller: Sendable {
    public static let githubLatestReleaseURL = URL(string: "https://api.github.com/repos/MetaCubeX/mihomo/releases/latest")!

    private let paths: MocatPaths
    private let session: URLSession

    public init(paths: MocatPaths = MocatPaths(), session: URLSession = .shared) {
        self.paths = paths
        self.session = session
    }

    // MARK: - Detection (Priority: Homebrew -> PATH -> Mocat Managed)

    public func detectInstallation(
        fileManager: FileManager = .default,
        environmentPath: String? = ProcessInfo.processInfo.environment["PATH"]
    ) async -> MihomoInstallation? {
        let homebrewCandidates = [
            "/opt/homebrew/bin/mihomo",
            "/usr/local/bin/mihomo",
        ]
        for path in homebrewCandidates where fileManager.isExecutableFile(atPath: path) {
            let version = await readBinaryVersion(at: path)
            return MihomoInstallation(path: path, source: .homebrew, version: version)
        }

        if let environmentPath {
            for dir in environmentPath.split(separator: ":") {
                let candidate = (String(dir) as NSString).appendingPathComponent("mihomo")
                if !homebrewCandidates.contains(candidate),
                   candidate != paths.managedMihomoPath,
                   fileManager.isExecutableFile(atPath: candidate) {
                    let version = await readBinaryVersion(at: candidate)
                    return MihomoInstallation(path: candidate, source: .path, version: version)
                }
            }
        }

        if fileManager.isExecutableFile(atPath: paths.managedMihomoPath) {
            let version = await readBinaryVersion(at: paths.managedMihomoPath)
            return MihomoInstallation(path: paths.managedMihomoPath, source: .managed, version: version)
        }

        return nil
    }

    public func detectHomebrewBinary(fileManager: FileManager = .default) -> String? {
        let candidates = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
        return candidates.first { fileManager.isExecutableFile(atPath: $0) }
    }

    public func readBinaryVersion(at path: String) async -> String? {
        guard let result = try? await CommandRunner.runAsync(path, ["-v"]), result.status == 0 else {
            return nil
        }
        return Self.parseVersionOutput(result.output)
    }

    // MARK: - Install & Upgrade

    /// Priority: 1. Homebrew (`brew install mihomo`)  2. GitHub Releases (`MetaCubeX/mihomo`).
    public func install(
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> MihomoInstallation {
        if let brewPath = detectHomebrewBinary() {
            onProgress(L10n.Settings.installingViaHomebrew())
            let result = try await CommandRunner.runAsync(brewPath, ["install", "mihomo"])
            guard result.status == 0 else {
                throw MocatError.installFailed(result.output.isEmpty ? "brew install mihomo failed" : result.output)
            }
            if let installed = await detectInstallation() {
                return installed
            }
        }

        return try await installFromGitHub(onProgress: onProgress)
    }

    public func checkForUpdate(current: MihomoInstallation) async throws -> MihomoUpdateInfo {
        if current.source == .homebrew, let brewPath = detectHomebrewBinary() {
            if let brewLatest = try? await fetchHomebrewLatestVersion(brewPath: brewPath) {
                let hasUpdate: Bool
                if let currentVersion = current.version {
                    hasUpdate = Self.isNewerVersion(brewLatest, than: currentVersion)
                } else {
                    hasUpdate = true
                }
                return MihomoUpdateInfo(
                    currentVersion: current.version,
                    latestVersion: brewLatest,
                    hasUpdate: hasUpdate,
                    source: .homebrew
                )
            }
        }

        let latestTag = try await fetchLatestGitHubTag()
        let hasUpdate: Bool
        if let currentVersion = current.version {
            hasUpdate = Self.isNewerVersion(latestTag, than: currentVersion)
        } else {
            hasUpdate = true
        }
        return MihomoUpdateInfo(
            currentVersion: current.version,
            latestVersion: latestTag,
            hasUpdate: hasUpdate,
            source: current.source
        )
    }

    public func upgrade(
        current: MihomoInstallation,
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> MihomoInstallation {
        if current.source == .homebrew, let brewPath = detectHomebrewBinary() {
            onProgress(L10n.Settings.upgradingViaHomebrew())
            let result = try await CommandRunner.runAsync(brewPath, ["upgrade", "mihomo"])
            if result.status != 0 && !result.output.localizedCaseInsensitiveContains("already installed") {
                throw MocatError.installFailed(result.output.isEmpty ? "brew upgrade mihomo failed" : result.output)
            }
            if let updated = await detectInstallation() {
                return updated
            }
        }

        return try await installFromGitHub(onProgress: onProgress)
    }

    public func uninstall(
        current: MihomoInstallation,
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws {
        onProgress(L10n.Settings.uninstalling())
        switch current.source {
        case .homebrew:
            guard let brewPath = detectHomebrewBinary() else {
                throw MocatError.commandFailed("Homebrew not found.")
            }
            let result = try await CommandRunner.runAsync(brewPath, ["uninstall", "mihomo"])
            guard result.status == 0 else {
                throw MocatError.commandFailed(result.output.isEmpty ? "brew uninstall mihomo failed" : result.output)
            }
        case .managed:
            let fm = FileManager.default
            if fm.fileExists(atPath: current.path) {
                try fm.removeItem(atPath: current.path)
            }
        case .path:
            throw MocatError.commandFailed(L10n.Settings.uninstallConfirmMessage(.path))
        }
    }

    // MARK: - Homebrew & GitHub Version Lookup

    private struct BrewInfoPayload: Decodable {
        struct Formula: Decodable {
            struct Versions: Decodable {
                let stable: String?
            }
            let versions: Versions
        }
        let formulae: [Formula]
    }

    private func fetchHomebrewLatestVersion(brewPath: String) async throws -> String? {
        let result = try await CommandRunner.runAsync(brewPath, ["info", "--json=v2", "mihomo"])
        guard result.status == 0, let data = result.output.data(using: .utf8) else {
            return nil
        }
        let payload = try JSONDecoder().decode(BrewInfoPayload.self, from: data)
        guard let stable = payload.formulae.first?.versions.stable, !stable.isEmpty else {
            return nil
        }
        return stable.hasPrefix("v") ? stable : "v\(stable)"
    }

    /// Resolves the latest release tag via `github.com/MetaCubeX/mihomo/releases/latest` redirect
    /// first (avoids unauthenticated GitHub REST API rate limits), falling back to the REST API.
    private func fetchLatestGitHubTag() async throws -> String {
        if let redirectURL = URL(string: "https://github.com/MetaCubeX/mihomo/releases/latest") {
            var request = URLRequest(url: redirectURL)
            request.httpMethod = "HEAD"
            request.timeoutInterval = 12
            request.setValue("Mocat", forHTTPHeaderField: "User-Agent")
            if let (_, response) = try? await session.data(for: request),
               let finalURL = response.url,
               let tag = Self.parseTagFromReleaseURL(finalURL) {
                return tag
            }
        }
        return try await fetchLatestRelease().tagName
    }

    public static func parseTagFromReleaseURL(_ url: URL) -> String? {
        let components = url.pathComponents
        guard let tagIndex = components.firstIndex(of: "tag"),
              tagIndex + 1 < components.count else {
            return nil
        }
        let tag = components[tagIndex + 1]
        return tag.isEmpty ? nil : tag
    }

    // MARK: - GitHub Releases Fallback

    private struct GitHubRelease: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: String
            let digest: String?

            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
                case digest
            }
        }

        let tagName: String
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case assets
        }
    }

    private func fetchLatestRelease() async throws -> GitHubRelease {
        var request = URLRequest(url: Self.githubLatestReleaseURL)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Mocat", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw MocatError.installFailed("GitHub API returned HTTP \(code)")
        }
        return try JSONDecoder().decode(GitHubRelease.self, from: data)
    }

    private func installFromGitHub(
        onProgress: @escaping @Sendable (String) -> Void
    ) async throws -> MihomoInstallation {
        onProgress(L10n.Settings.downloadingFromGitHub())
        let release = try await fetchLatestRelease()
        let arch = Self.currentArchToken()
        guard let assetName = Self.selectDarwinAssetName(from: release.assets.map(\.name), arch: arch),
              let asset = release.assets.first(where: { $0.name == assetName }),
              let downloadURL = URL(string: asset.browserDownloadURL) else {
            throw MocatError.installFailed("No compatible macOS (\(arch)) asset found in \(release.tagName).")
        }

        var downloadRequest = URLRequest(url: downloadURL)
        downloadRequest.timeoutInterval = 60
        downloadRequest.setValue("Mocat", forHTTPHeaderField: "User-Agent")
        let (gzData, downloadResponse) = try await session.data(for: downloadRequest)
        guard let http = downloadResponse as? HTTPURLResponse, (200..<300).contains(http.statusCode), !gzData.isEmpty else {
            throw MocatError.installFailed("Failed to download \(asset.name)")
        }

        // Verify SHA-256 digest before decompressing or executing anything.
        let actualSHA256 = SHA256.hash(data: gzData).map { String(format: "%02x", $0) }.joined()
        if let expectedDigest = Self.parseSHA256Digest(asset.digest) {
            guard actualSHA256 == expectedDigest else {
                throw MocatError.installFailed("SHA-256 checksum mismatch for \(asset.name).")
            }
        } else if let checksumAsset = release.assets.first(where: { $0.name.lowercased().contains("sha256") }),
                  let checksumURL = URL(string: checksumAsset.browserDownloadURL),
                  let (checksumData, _) = try? await session.data(from: checksumURL),
                  let checksumText = String(data: checksumData, encoding: .utf8),
                  let expected = Self.extractSHA256(forAssetName: asset.name, fromChecksumText: checksumText) {
            guard actualSHA256 == expected else {
                throw MocatError.installFailed("SHA-256 checksum mismatch for \(asset.name).")
            }
        } else {
            throw MocatError.installFailed("Release \(release.tagName) does not publish a verifiable SHA-256 checksum for \(asset.name).")
        }

        try paths.ensureDirectoriesExist()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("mocat-mihomo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let gzURL = tempDir.appendingPathComponent(asset.name)
        try gzData.write(to: gzURL, options: .atomic)

        let gunzipResult = try await CommandRunner.runAsync("/usr/bin/gunzip", ["-f", gzURL.path])
        guard gunzipResult.status == 0 else {
            throw MocatError.installFailed("Failed to decompress archive: \(gunzipResult.output)")
        }

        let extractedPath = String(gzURL.path.dropLast(3)) // strip ".gz"
        let chmodResult = try await CommandRunner.runAsync("/bin/chmod", ["+x", extractedPath])
        guard chmodResult.status == 0 else {
            throw MocatError.installFailed("Failed to set executable permission.")
        }

        onProgress(L10n.Settings.verifyingBinary())
        guard let verifiedVersion = await readBinaryVersion(at: extractedPath) else {
            throw MocatError.installFailed("Downloaded mihomo binary failed verification (`mihomo -v`).")
        }

        let targetURL = URL(fileURLWithPath: paths.managedMihomoPath)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
        try FileManager.default.moveItem(at: URL(fileURLWithPath: extractedPath), to: targetURL)

        return MihomoInstallation(path: targetURL.path, source: .managed, version: verifiedVersion)
    }

    // MARK: - Pure Helpers (Unit-Testable)

    public static func currentArchToken() -> String {
        #if arch(arm64)
        return "arm64"
        #else
        return "amd64"
        #endif
    }

    public static func parseVersionOutput(_ output: String) -> String? {
        // Examples:
        // - "Mihomo Meta 1.19.36 darwin arm64 with go1.27.5 ..." (Homebrew)
        // - "Mihomo Meta v1.19.35 darwin arm64 ..." (GitHub Release)
        // - "v1.19.35"
        let tokens = output.split(whereSeparator: { $0.isWhitespace })
        for token in tokens {
            let str = String(token)
            let stripped = str.hasPrefix("v") ? String(str.dropFirst()) : str
            let parts = stripped.split(separator: ".")
            if parts.count >= 2,
               parts.prefix(2).allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) {
                return str.hasPrefix("v") ? str : "v\(str)"
            }
        }
        return nil
    }

    public static func selectDarwinAssetName(from assetNames: [String], arch: String) -> String? {
        let prefix = "mihomo-darwin-\(arch)-"
        let candidates = assetNames.filter {
            $0.hasPrefix(prefix) && $0.hasSuffix(".gz") && !$0.contains("go120") && !$0.contains("go122")
        }
        // Prefer standard release without "-compatible" or CPU level suffixes ("-v1-", "-v2-", "-v3-").
        if let standard = candidates.first(where: {
            !$0.contains("compatible")
                && !$0.contains("-v1-")
                && !$0.contains("-v2-")
                && !$0.contains("-v3-")
        }) {
            return standard
        }
        if let compatible = candidates.first(where: { $0.contains("compatible") }) {
            return compatible
        }
        return candidates.first
    }

    public static func parseSHA256Digest(_ digest: String?) -> String? {
        guard let digest = digest?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              digest.hasPrefix("sha256:") else {
            return nil
        }
        let hex = String(digest.dropFirst("sha256:".count))
        guard hex.count == 64, hex.allSatisfy(\.isHexDigit) else { return nil }
        return hex
    }

    public static func extractSHA256(forAssetName assetName: String, fromChecksumText text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count >= 2 else { continue }
            let hash = parts[0].lowercased()
            let file = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "*"))
            if file == assetName || file.hasSuffix("/\(assetName)"),
               hash.count == 64,
               hash.allSatisfy(\.isHexDigit) {
                return hash
            }
        }
        return nil
    }

    public static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let lhs = numericVersionParts(candidate)
        let rhs = numericVersionParts(current)
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let l = index < lhs.count ? lhs[index] : 0
            let r = index < rhs.count ? rhs[index] : 0
            if l != r { return l > r }
        }
        return false
    }

    private static func numericVersionParts(_ version: String) -> [Int] {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^v", with: "", options: .regularExpression)
        let mainPart = trimmed.split(separator: "-").first.map(String.init) ?? trimmed
        return mainPart.split(separator: ".").compactMap { Int($0) }
    }
}
