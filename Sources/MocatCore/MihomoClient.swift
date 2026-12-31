import Foundation

public struct MihomoClient: Sendable {
    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 3
        configuration.timeoutIntervalForResource = 10
        return URLSession(configuration: configuration)
    }()

    private let baseURL: URL
    private let secret: String?
    private let session: URLSession

    public init(baseURL: URL, secret: String? = nil, session: URLSession? = nil) {
        self.baseURL = baseURL
        self.secret = secret
        self.session = session ?? Self.defaultSession
    }

    public func fetchVersion() async throws -> MihomoVersion {
        let data = try await request("version")
        return try decode(MihomoVersion.self, from: data, endpoint: "/version")
    }

    public func fetchConfig() async throws -> MihomoRuntimeConfig {
        let data = try await request("configs")
        return try decode(RuntimeResponse.self, from: data, endpoint: "/configs").config
    }

    public func setMode(_ mode: ProxyMode) async throws {
        _ = try await request("configs", method: "PATCH", body: ["mode": mode.rawValue])
    }

    public func setTun(enabled: Bool) async throws {
        _ = try await request("configs", method: "PATCH", body: ["tun": ["enable": enabled]])
    }

    public func reloadConfig(path: String) async throws {
        _ = try await request(
            "configs", method: "PUT", query: [URLQueryItem(name: "force", value: "true")],
            body: ["path": path, "payload": ""], timeout: 10
        )
    }

    private func request(
        _ endpoint: String, method: String = "GET", query: [URLQueryItem]? = nil,
        body: [String: Any]? = nil, timeout: TimeInterval = 3
    ) async throws -> Data {
        let endpointURL = baseURL.appendingPathComponent(endpoint)
        guard var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: false) else {
            throw MocatError.missingControllerConfig
        }
        components.queryItems = query
        guard let url = components.url else { throw MocatError.missingControllerConfig }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        if let secret, !secret.isEmpty {
            request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw MocatError.apiError("Invalid HTTP response for \(method) /\(endpoint)")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw MocatError.apiError("HTTP \(httpResponse.statusCode) for \(method) /\(endpoint)")
        }
        return data
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from data: Data, endpoint: String) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw MocatError.apiError("Invalid JSON response from \(endpoint)")
        }
    }

    private struct RuntimeResponse: Decodable {
        enum CodingKeys: String, CodingKey {
            case mode, port, tun
            case mixedPort = "mixed-port"
            case socksPort = "socks-port"
        }

        struct Tun: Decodable { let enable: Bool }

        let config: MihomoRuntimeConfig

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            let mode = (try? values.decode(String.self, forKey: .mode)).flatMap {
                ProxyMode(rawValue: $0.trimmingCharacters(in: .whitespaces).lowercased())
            }
            let tun = try? values.decode(Tun.self, forKey: .tun)
            config = MihomoRuntimeConfig(
                mode: mode ?? .rule,
                mixedPort: Self.port(.mixedPort, in: values),
                port: Self.port(.port, in: values),
                socksPort: Self.port(.socksPort, in: values),
                tunEnabled: tun?.enable ?? false
            )
        }

        private static func port(_ key: CodingKeys, in values: KeyedDecodingContainer<CodingKeys>) -> Int? {
            let number = (try? values.decode(Int.self, forKey: key))
                ?? (try? values.decode(String.self, forKey: key)).flatMap(Int.init)
            guard let number, (0...65535).contains(number) else { return nil }
            return number
        }
    }
}
