import Foundation

public enum ProxyMode: String, CaseIterable, Sendable, Codable {
    case rule
    case global
    case direct
}

public enum MihomoSource: String, Equatable, Sendable, Codable {
    case homebrew
    case path
    case managed
}

public struct MihomoInstallation: Equatable, Sendable {
    public var path: String
    public var source: MihomoSource
    public var version: String?

    public init(path: String, source: MihomoSource, version: String? = nil) {
        self.path = path
        self.source = source
        self.version = version
    }
}

public struct MihomoUpdateInfo: Equatable, Sendable {
    public var currentVersion: String?
    public var latestVersion: String
    public var hasUpdate: Bool
    public var source: MihomoSource

    public init(currentVersion: String?, latestVersion: String, hasUpdate: Bool, source: MihomoSource) {
        self.currentVersion = currentVersion
        self.latestVersion = latestVersion
        self.hasUpdate = hasUpdate
        self.source = source
    }
}

public struct SubscriptionProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var url: String
    public var lastUpdatedAt: Date?
    public var lastError: String?

    public init(
        id: UUID = UUID(),
        name: String,
        url: String,
        lastUpdatedAt: Date? = nil,
        lastError: String? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.lastUpdatedAt = lastUpdatedAt
        self.lastError = lastError
    }
}

public struct MihomoConfigSummary: Equatable, Sendable {
    public var mixedPort: Int?
    public var httpPort: Int?
    public var socksPort: Int?
    public var externalController: String?
    public var secret: String?
    public var externalUI: String?
    public var dnsEnabled: Bool
    public var tunEnabled: Bool

    public init(
        mixedPort: Int? = nil,
        httpPort: Int? = nil,
        socksPort: Int? = nil,
        externalController: String? = nil,
        secret: String? = nil,
        externalUI: String? = nil,
        dnsEnabled: Bool = false,
        tunEnabled: Bool = false
    ) {
        self.mixedPort = mixedPort
        self.httpPort = httpPort
        self.socksPort = socksPort
        self.externalController = externalController
        self.secret = secret
        self.externalUI = externalUI
        self.dnsEnabled = dnsEnabled
        self.tunEnabled = tunEnabled
    }

    public var effectiveHTTPPort: Int? {
        let candidate = mixedPort ?? httpPort
        return candidate.flatMap { (1...65535).contains($0) ? $0 : nil }
    }

    public var effectiveSOCKSPort: Int? {
        let candidate = mixedPort ?? socksPort
        return candidate.flatMap { (1...65535).contains($0) ? $0 : nil }
    }

    public var controllerHostPort: (host: String, port: Int)? {
        guard let raw = externalController?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let cleaned = raw
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "https://", with: "")
        if cleaned.hasPrefix(":") {
            guard let port = Int(cleaned.dropFirst()), port > 0 else { return nil }
            return ("127.0.0.1", port)
        }
        if cleaned.hasPrefix("[") {
            guard let endBracket = cleaned.firstIndex(of: "]") else { return nil }
            let host = String(cleaned[cleaned.index(after: cleaned.startIndex)..<endBracket])
            let afterBracket = cleaned[cleaned.index(after: endBracket)...]
            guard afterBracket.hasPrefix(":"), let port = Int(afterBracket.dropFirst()), port > 0 else {
                return nil
            }
            let normalizedHost = (host == "::" || host == "0.0.0.0") ? "127.0.0.1" : host
            return (normalizedHost, port)
        }
        let parts = cleaned.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let port = Int(parts[1]), port > 0 else {
            return nil
        }
        let rawHost = String(parts[0])
        let host = (rawHost.isEmpty || rawHost == "0.0.0.0" || rawHost == "::") ? "127.0.0.1" : rawHost
        return (host, port)
    }

    public var controllerBaseURL: URL? {
        guard let (host, port) = controllerHostPort else { return nil }
        let formattedHost = host.contains(":") ? "[\(host)]" : host
        return URL(string: "http://\(formattedHost):\(port)")
    }

    public var webUIURL: URL? {
        guard let (host, port) = controllerHostPort,
              let baseURL = controllerBaseURL,
              var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = "/ui/"
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "hostname", value: host),
            URLQueryItem(name: "port", value: String(port)),
        ]
        if let secret, !secret.isEmpty {
            queryItems.append(URLQueryItem(name: "secret", value: secret))
        }
        components.queryItems = queryItems
        return components.url
    }
}

public struct MihomoRuntimeConfig: Equatable, Sendable {
    public var mode: ProxyMode
    public var mixedPort: Int?
    public var port: Int?
    public var socksPort: Int?
    public var tunEnabled: Bool

    public init(
        mode: ProxyMode = .rule,
        mixedPort: Int? = nil,
        port: Int? = nil,
        socksPort: Int? = nil,
        tunEnabled: Bool = false
    ) {
        self.mode = mode
        self.mixedPort = mixedPort
        self.port = port
        self.socksPort = socksPort
        self.tunEnabled = tunEnabled
    }
}

public struct MihomoVersion: Equatable, Sendable, Codable {
    public var version: String
    public var meta: Bool?

    public init(version: String, meta: Bool? = nil) {
        self.version = version
        self.meta = meta
    }
}

public struct CoreStatusSnapshot: Equatable, Sendable {
    public var isRunning: Bool
    public var version: String?
    public var mode: ProxyMode
    public var tunEnabled: Bool
    public var systemProxyEnabled: Bool
    public var tunAuthorized: Bool
    public var installation: MihomoInstallation?
    public var activeSubscriptionID: UUID?
    public var configSummary: MihomoConfigSummary
    public var lastError: String?

    public init(
        isRunning: Bool = false,
        version: String? = nil,
        mode: ProxyMode = .rule,
        tunEnabled: Bool = false,
        systemProxyEnabled: Bool = false,
        tunAuthorized: Bool = false,
        installation: MihomoInstallation? = nil,
        activeSubscriptionID: UUID? = nil,
        configSummary: MihomoConfigSummary = MihomoConfigSummary(),
        lastError: String? = nil
    ) {
        self.isRunning = isRunning
        self.version = version
        self.mode = mode
        self.tunEnabled = tunEnabled
        self.systemProxyEnabled = systemProxyEnabled
        self.tunAuthorized = tunAuthorized
        self.installation = installation
        self.activeSubscriptionID = activeSubscriptionID
        self.configSummary = configSummary
        self.lastError = lastError
    }
}

public enum MocatError: LocalizedError, Sendable {
    case binaryNotFound
    case noActiveSubscription
    case invalidSubscriptionURL(String)
    case subscriptionFetchFailed(String)
    case configNotFound(String)
    case missingControllerConfig
    case missingProxyPort
    case validationFailed(String)
    case apiError(String)
    case commandFailed(String)
    case tunNotAuthorized
    case installFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            return L10n.Error.binaryNotFound()
        case .noActiveSubscription:
            return L10n.Error.noActiveSubscription()
        case .invalidSubscriptionURL(let url):
            return L10n.Error.invalidSubscriptionURL(url)
        case .subscriptionFetchFailed(let detail):
            return L10n.Error.subscriptionFetchFailed(detail)
        case .configNotFound(let path):
            return L10n.Error.configNotFound(path)
        case .missingControllerConfig:
            return L10n.Error.missingControllerConfig()
        case .missingProxyPort:
            return L10n.Error.missingProxyPort()
        case .validationFailed(let output):
            return L10n.Error.validationFailed(output)
        case .apiError(let message):
            return L10n.Error.apiError(message)
        case .commandFailed(let message):
            return message
        case .tunNotAuthorized:
            return L10n.Error.tunNotAuthorized()
        case .installFailed(let message):
            return L10n.Error.installFailed(message)
        case .cancelled:
            return L10n.Error.cancelled()
        }
    }
}
