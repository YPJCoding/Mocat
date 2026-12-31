import Foundation
import Testing
@testable import MocatCore

@Test func fetchesMihomoVersionWithBearerAuth() async throws {
    let mock = try MockMihomo(secret: "token", body: #"{"version":"v1.19.0","meta":true}"#)
    let version = try await mock.client.fetchVersion()
    #expect(version == MihomoVersion(version: "v1.19.0", meta: true))
    let request = try #require(mock.requests.first)
    #expect(mock.requests.count == 1)
    #expect(request.method == "GET")
    #expect(request.url.path == "/version")
    #expect(request.authorization == "Bearer token")
    #expect(request.timeout == 3)
}

@Test func fetchesMihomoConfigWithoutAuth() async throws {
    let mock = try MockMihomo(secret: "", body: #"{"mode":"gLoBaL","mixed-port":7890,"port":"8080","socks-port":1080,"tun":{"enable":true}}"#)
    let config = try await mock.client.fetchConfig()
    #expect(config == MihomoRuntimeConfig(mode: .global, mixedPort: 7890, port: 8080, socksPort: 1080, tunEnabled: true))
    let request = try #require(mock.requests.first)
    #expect(request.method == "GET")
    #expect(request.url.path == "/configs")
    #expect(request.authorization == nil)
}

@Test(arguments: ["{}", #"{"mode":false,"mixed-port":true,"port":-1,"socks-port":65536,"tun":{"enable":"true"}}"#])
func acceptsMissingOrIllTypedRuntimeFields(json: String) async throws {
    let mock = try MockMihomo(body: json)
    let config = try await mock.client.fetchConfig()
    #expect(config == MihomoRuntimeConfig())
}

@Test(arguments: ProxyMode.allCases)
func patchesOutboundMode(mode: ProxyMode) async throws {
    let mock = try MockMihomo(secret: "token", status: 204)
    try await mock.client.setMode(mode)
    let request = try #require(mock.requests.first)
    #expect(request.method == "PATCH")
    #expect(request.url.path == "/configs")
    #expect(request.authorization == "Bearer token")
    #expect(request.contentType == "application/json")
    #expect(try request.json() as? [String: String] == ["mode": mode.rawValue])
}

@Test(arguments: [true, false])
func patchesTunEnable(enabled: Bool) async throws {
    let mock = try MockMihomo(status: 204)
    try await mock.client.setTun(enabled: enabled)
    let request = try #require(mock.requests.first)
    #expect(request.method == "PATCH")
    #expect(request.url.path == "/configs")
    #expect(request.contentType == "application/json")
    #expect(try request.json() as? [String: [String: Bool]] == ["tun": ["enable": enabled]])
}

@Test func reloadsConfigWithForceAndEmptyPayload() async throws {
    let mock = try MockMihomo(status: 204)
    let path = "/Users/test/mihomo with spaces/配置 #1.yaml"
    try await mock.client.reloadConfig(path: path)
    let request = try #require(mock.requests.first)
    #expect(request.method == "PUT")
    #expect(request.url.path == "/configs")
    #expect(request.url.query == "force=true")
    #expect(request.contentType == "application/json")
    #expect(request.timeout == 10)
    #expect(try request.json() as? [String: String] == ["path": path, "payload": ""])
}

@Test(arguments: [301, 401, 404, 500])
func reportsHTTPErrorStatus(status: Int) async throws {
    let mock = try MockMihomo(status: status, body: #"{"version":"ignored"}"#)
    await #expect {
        _ = try await mock.client.fetchVersion()
    } throws: { error in
        guard case MocatError.apiError(let message) = error else { return false }
        return message.contains("HTTP \(status)") && message.contains("GET /version")
    }
}

@Test func reportsMalformedAPIResponse() async throws {
    let mock = try MockMihomo(body: "<html></html>")
    await #expect {
        _ = try await mock.client.fetchConfig()
    } throws: { error in
        guard case MocatError.apiError(let message) = error else { return false }
        return message.contains("/configs")
    }
}

private final class MockMihomo {
    let client: MihomoClient
    private let session: URLSession
    private let host: String
    private let fixture: MockFixture

    var requests: [RecordedRequest] { fixture.requests }

    init(secret: String? = nil, status: Int = 200, body: String = "") throws {
        host = "\(UUID().uuidString.lowercased()).invalid"
        let url = try #require(URL(string: "http://\(host):9090"))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MihomoURLProtocol.self]
        session = URLSession(configuration: configuration)
        client = MihomoClient(baseURL: url, secret: secret, session: session)
        fixture = MockFixture(status: status, data: Data(body.utf8))
        MihomoURLProtocol.registry.insert(fixture, for: host)
    }

    deinit {
        session.invalidateAndCancel()
        MihomoURLProtocol.registry.remove(host)
    }
}

private struct RecordedRequest: Sendable {
    let url: URL
    let method: String?
    let authorization: String?
    let contentType: String?
    let timeout: TimeInterval
    let body: Data?

    init(url: URL, request: URLRequest) {
        self.url = url
        method = request.httpMethod
        authorization = request.value(forHTTPHeaderField: "Authorization")
        contentType = request.value(forHTTPHeaderField: "Content-Type")
        timeout = request.timeoutInterval
        body = request.httpBody ?? request.httpBodyStream.flatMap { stream in
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 1024)
            var data = Data()
            while true {
                let count = stream.read(&bytes, maxLength: bytes.count)
                if count < 0 { return nil }
                if count == 0 { return data }
                data.append(contentsOf: bytes.prefix(count))
            }
        }
    }

    func json() throws -> Any {
        try JSONSerialization.jsonObject(with: #require(body))
    }
}

private final class MockFixture: @unchecked Sendable {
    let status: Int
    let data: Data
    private let lock = NSLock()
    private var recorded: [RecordedRequest] = []

    init(status: Int, data: Data) {
        self.status = status
        self.data = data
    }

    var requests: [RecordedRequest] { lock.withLock { recorded } }

    func record(_ request: RecordedRequest) {
        lock.withLock { recorded.append(request) }
    }
}

private final class MockRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var fixtures: [String: MockFixture] = [:]

    func insert(_ fixture: MockFixture, for host: String) {
        lock.withLock { fixtures[host] = fixture }
    }

    func remove(_ host: String) {
        lock.withLock { fixtures[host] = nil }
    }

    func fixture(for host: String) -> MockFixture? {
        lock.withLock { fixtures[host] }
    }
}

private final class MihomoURLProtocol: URLProtocol, @unchecked Sendable {
    static let registry = MockRegistry()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host, let fixture = Self.registry.fixture(for: host),
              let response = HTTPURLResponse(url: url, statusCode: fixture.status, httpVersion: "HTTP/1.1", headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        fixture.record(RecordedRequest(url: url, request: request))
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !fixture.data.isEmpty { client?.urlProtocol(self, didLoad: fixture.data) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
