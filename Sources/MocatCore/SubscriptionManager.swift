import Foundation

public struct SubscriptionManager: Sendable {
    private let paths: MocatPaths
    private let session: URLSession

    public init(paths: MocatPaths = MocatPaths(), session: URLSession = .shared) {
        self.paths = paths
        self.session = session
    }

    public static func defaultName(for urlString: String) -> String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = URL(string: trimmed)?.host?.lowercased(), !host.isEmpty else {
            return "Subscription"
        }
        // Keep IPv4/IPv6 addresses as-is.
        if host.contains(":") || host.allSatisfy({ $0.isNumber || $0 == "." }) {
            return host
        }
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return host }

        let genericSubdomains: Set<String> = ["www", "sub", "subscribe", "api", "cdn", "dl", "link", "url", "get", "s"]
        if labels.count >= 3, genericSubdomains.contains(labels[0]) {
            return labels[1]
        }
        return labels[0]
    }

    /// Extracts a friendly subscription name from HTTP `Content-Disposition` filename if present.
    public static func extractFilename(fromContentDisposition header: String?) -> String? {
        guard let header, !header.isEmpty else { return nil }
        // Match RFC 5987 `filename*=UTF-8''...` first, then `filename="..."` / `filename=...`
        let parts = header.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        var rawName: String?
        for part in parts {
            let lower = part.lowercased()
            if lower.hasPrefix("filename*=") {
                var value = String(part.dropFirst("filename*=".count)).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if let range = value.range(of: "''") {
                    value = String(value[range.upperBound...])
                }
                rawName = value.removingPercentEncoding ?? value
                break
            } else if lower.hasPrefix("filename="), rawName == nil {
                let value = String(part.dropFirst("filename=".count)).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                rawName = value.removingPercentEncoding ?? value
            }
        }
        guard var name = rawName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }
        for ext in [".yaml", ".yml", ".conf", ".txt"] where name.lowercased().hasSuffix(ext) {
            name = String(name.dropLast(ext.count))
        }
        let lowerName = name.lowercased()
        // Ignore generic filenames like "config" or "clash".
        if name.isEmpty || ["config", "clash", "mihomo", "subscribe", "sub"].contains(lowerName) {
            return nil
        }
        return name
    }

    public static func validateURL(_ raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host, !host.isEmpty else {
            throw MocatError.invalidSubscriptionURL(raw)
        }
        return url
    }

    /// Fetches the remote subscription YAML, validates it with `mihomo -t` when a binary is
    /// available, and atomically writes it to the profile cache path (preserving any existing
    /// cached file on failure). Returns the cached file URL and an optional suggested display name.
    public func fetchAndSave(
        profile: SubscriptionProfile,
        mihomoBinaryPath: String?
    ) async throws -> (fileURL: URL, suggestedName: String?) {
        let url = try Self.validateURL(profile.url)
        try paths.ensureDirectoriesExist()

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("clash.meta", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw MocatError.subscriptionFetchFailed(error.localizedDescription)
        }

        let httpResponse = response as? HTTPURLResponse
        if let http = httpResponse, !(200..<300).contains(http.statusCode) {
            throw MocatError.subscriptionFetchFailed("HTTP \(http.statusCode)")
        }

        guard !data.isEmpty,
              let text = String(data: data, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MocatError.subscriptionFetchFailed("Empty response body")
        }

        let targetURL = paths.profileFileURL(id: profile.id)
        let tempURL = paths.profilesDirectory.appendingPathComponent(".\(profile.id.uuidString).\(UUID().uuidString).tmp.yaml")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try data.write(to: tempURL, options: .atomic)

        if let mihomoBinaryPath, FileManager.default.isExecutableFile(atPath: mihomoBinaryPath) {
            let check = try await CommandRunner.runAsync(
                mihomoBinaryPath,
                ["-t", "-d", paths.runtimeDirectory.path, "-f", tempURL.path]
            )
            if check.status != 0 {
                throw MocatError.validationFailed(check.output.isEmpty ? "exit \(check.status)" : check.output)
            }
        }

        if FileManager.default.fileExists(atPath: targetURL.path) {
            _ = try FileManager.default.replaceItemAt(targetURL, withItemAt: tempURL)
        } else {
            try FileManager.default.moveItem(at: tempURL, to: targetURL)
        }

        let suggestedName = Self.extractFilename(fromContentDisposition: httpResponse?.value(forHTTPHeaderField: "Content-Disposition"))
        return (targetURL, suggestedName)
    }

    public func deleteCachedFile(for id: UUID) {
        let url = paths.profileFileURL(id: id)
        try? FileManager.default.removeItem(at: url)
    }
}
