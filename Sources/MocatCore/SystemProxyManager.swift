import Dispatch
import Foundation
import SystemConfiguration

public struct SystemProxyManager: Sendable {
    private static let queue = DispatchQueue(label: "io.github.ypjcoding.mocat.system-proxy", qos: .userInitiated)
    private static let loopback = "127.0.0.1"
    private static let bypassDomains = [
        loopback,
        "localhost",
        "*.local",
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "169.254/16",
        "<local>",
        "timestamp.apple.com",
    ]

    private enum Proxy: String, CaseIterable {
        case http = "webproxy"
        case https = "securewebproxy"
        case socks = "socksfirewallproxy"
    }

    struct ProxySettings: Equatable {
        var enabled = false
        var server: String?
        var port: Int?
    }

    // Accessed only on `queue`, including during synchronous quit cleanup.
    private final class Ownership: @unchecked Sendable {
        var modifiedServices: Set<String> = []
        var closing = false
    }

    private let ownership = Ownership()

    public init() {}

    public func enableProxy(httpPort: Int?, socksPort: Int?) async throws {
        let ports = Self.proxyPorts(http: httpPort, socks: socksPort)
        guard !ports.isEmpty else { throw MocatError.missingProxyPort }
        try await Self.perform {
            guard !ownership.closing else { throw MocatError.cancelled }
            let targetServices = try Self.targetServicesForEnable()
            guard !targetServices.isEmpty else {
                throw MocatError.commandFailed("No enabled network services")
            }
            for service in targetServices {
                ownership.modifiedServices.insert(service)
                // `-setwebproxy` / `-setsecurewebproxy` / `-setsocksfirewallproxy` turn the proxy on automatically.
                for (proxy, port) in ports {
                    try Self.networkSetup(["-set\(proxy.rawValue)", service, Self.loopback, String(port)])
                }
                try Self.networkSetup(["-setproxybypassdomains", service] + Self.bypassDomains)
            }
        }
    }

    public func disableProxy() async throws {
        try await Self.perform { try disable() }
    }

    public func disableProxySync() {
        Self.queue.sync { try? disable() }
    }

    func disableProxySyncOnQuit() {
        Self.queue.sync {
            ownership.closing = true
            if !ownership.modifiedServices.isEmpty {
                try? disable()
            }
        }
    }

    /// Reads macOS's active system proxy state directly from `SCDynamicStore` (< 1ms, no subprocess).
    public func isProxyEnabled(expectedHTTPPort: Int?, expectedSOCKSPort: Int?) async -> Bool {
        let ports = Self.proxyPorts(http: expectedHTTPPort, socks: expectedSOCKSPort)
        guard !ports.isEmpty else { return false }
        guard let raw = SCDynamicStoreCopyProxies(nil) as? [String: Any] else { return false }

        for (proxy, expectedPort) in ports {
            let (enableKey, hostKey, portKey): (String, String, String) = switch proxy {
            case .http:
                (kSCPropNetProxiesHTTPEnable as String, kSCPropNetProxiesHTTPProxy as String, kSCPropNetProxiesHTTPPort as String)
            case .https:
                (kSCPropNetProxiesHTTPSEnable as String, kSCPropNetProxiesHTTPSProxy as String, kSCPropNetProxiesHTTPSPort as String)
            case .socks:
                (kSCPropNetProxiesSOCKSEnable as String, kSCPropNetProxiesSOCKSProxy as String, kSCPropNetProxiesSOCKSPort as String)
            }
            let enabled = (raw[enableKey] as? NSNumber)?.intValue == 1
            let host = raw[hostKey] as? String
            let port = (raw[portKey] as? NSNumber)?.intValue
            guard enabled, host == Self.loopback, port == expectedPort else { return false }
        }
        return true
    }

    // MARK: - Service Discovery (SCDynamicStore primary service + fallback)

    /// Resolves the primary active network service name (e.g. "Wi-Fi") in memory via `SCDynamicStore`.
    static func activePrimaryServiceName() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "io.github.ypjcoding.mocat" as CFString, nil, nil) else {
            return nil
        }
        let stateKeys = ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6"]
        var serviceID: String?
        for key in stateKeys {
            if let dict = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
               let primary = dict["PrimaryService"] as? String,
               !primary.isEmpty {
                serviceID = primary
                break
            }
        }
        guard let serviceID,
              let prefs = SCPreferencesCreate(nil, "io.github.ypjcoding.mocat" as CFString, nil),
              let service = SCNetworkServiceCopy(prefs, serviceID as CFString),
              let name = SCNetworkServiceGetName(service) as String?,
              !name.isEmpty else {
            return nil
        }
        return name
    }

    static func parseNetworkServices(_ output: String) -> [String] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let name = line.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !name.hasPrefix("*"),
                  !name.hasPrefix("An asterisk (") else { return nil }
            return name
        }
    }

    static func parseProxySettings(_ output: String) -> ProxySettings {
        var settings = ProxySettings()
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            switch key {
            case "enabled": settings.enabled = value.lowercased() == "yes"
            case "server": settings.server = value.isEmpty ? nil : value
            case "port": settings.port = Int(value)
            default: break
            }
        }
        return settings
    }

    private static func proxyPorts(http: Int?, socks: Int?) -> [(Proxy, Int)] {
        Proxy.allCases.compactMap { proxy in
            guard let port = proxy == .socks ? socks : http, (1...65535).contains(port) else { return nil }
            return (proxy, port)
        }
    }

    private static func targetServicesForEnable() throws -> [String] {
        if let primary = activePrimaryServiceName() {
            return [primary]
        }
        if let first = try allEnabledServices().first {
            return [first]
        }
        return []
    }

    private static func allEnabledServices() throws -> [String] {
        try parseNetworkServices(networkSetup(["-listallnetworkservices"]))
    }

    private func disable() throws {
        var targets = ownership.modifiedServices
        if let primary = Self.activePrimaryServiceName() {
            targets.insert(primary)
        }
        if targets.isEmpty {
            targets = Set(try Self.allEnabledServices())
        }

        var firstError: (any Error)?
        for service in targets {
            for proxy in Proxy.allCases {
                do {
                    try Self.networkSetup(["-set\(proxy.rawValue)state", service, "off"])
                } catch {
                    if firstError == nil { firstError = error }
                }
            }
        }
        if let firstError { throw firstError }
        ownership.modifiedServices.removeAll()
    }

    @discardableResult
    private static func networkSetup(_ arguments: [String]) throws -> String {
        let result = try CommandRunner.run("/usr/sbin/networksetup", arguments)
        try result.requireSuccess("networksetup \(arguments[0])")
        if result.output.hasPrefix("** Error") || result.output.hasPrefix("Error:") {
            throw MocatError.commandFailed(result.output)
        }
        return result.output
    }

    private static func perform<Value: Sendable>(_ body: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result(catching: body)) }
        }
    }
}
