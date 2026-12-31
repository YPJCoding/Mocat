import Foundation
import Testing
@testable import MocatCore

@Test func parsesTopLevelMihomoSettings() {
    let summary = ConfigParser.parse(yaml: """
        mixed-port: 7890
        port: '8080' # HTTP
        socks-port: "1080"
        external-controller: 127.0.0.1:9090
        secret: unquoted#literal # comment
        external-ui: ./dashboard files
        proxies:
          - port: 443
            secret: ignored
        """)

    #expect(summary == MihomoConfigSummary(
        mixedPort: 7890, httpPort: 8080, socksPort: 1080, externalController: "127.0.0.1:9090",
        secret: "unquoted#literal", externalUI: "./dashboard files"
    ))
    #expect(summary.effectiveHTTPPort == 7890)
    #expect(summary.effectiveSOCKSPort == 7890)
}

@Test(arguments: [
    ("secret: 'it''s # literal' # comment", "it's # literal"),
    (#"secret: "an escaped \"quote\" and # literal \u263A" # comment"#, "an escaped \"quote\" and # literal ☺"),
    (#"secret: "  spaced  ""#, "  spaced  "),
    ("secret: plain secret # comment", "plain secret"),
    ("secret: ''", ""),
])
func parsesSecret(yaml: String, expected: String) {
    #expect(ConfigParser.parse(yaml: yaml).secret == expected)
}

@Test(arguments: [":9090", "0.0.0.0:9090", "[::]:9090"])
func normalizesWildcardController(controller: String) throws {
    let summary = ConfigParser.parse(yaml: "external-controller: '\(controller)'\nsecret: 'two words #?&='")
    #expect(summary.controllerHostPort?.host == "127.0.0.1")
    #expect(summary.controllerHostPort?.port == 9090)
    #expect(summary.controllerBaseURL?.absoluteString == "http://127.0.0.1:9090")

    let url = try #require(summary.webUIURL)
    let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(components.path == "/ui/")
    #expect(components.host == "127.0.0.1")
    #expect(components.queryItems == [
        URLQueryItem(name: "hostname", value: "127.0.0.1"),
        URLQueryItem(name: "port", value: "9090"),
        URLQueryItem(name: "secret", value: "two words #?&="),
    ])
}

@Test func buildsWebUIURLForExplicitIPv6WithoutSecret() throws {
    let summary = ConfigParser.parse(yaml: "external-controller: '[::1]:9090'\nsecret: ''")
    #expect(summary.controllerBaseURL?.absoluteString == "http://[::1]:9090")
    let url = try #require(summary.webUIURL)
    let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(components.queryItems == [
        URLQueryItem(name: "hostname", value: "::1"), URLQueryItem(name: "port", value: "9090"),
    ])
}

@Test func readsOnlyDirectSectionChildrenWithCRLF() {
    let yaml = [
        "dns: # resolver", "  cache:", "    enable: false", "  enable: TrUe # yes", "",
        "tun:", "    enable: true", "    override:", "        enable: false",
        "other:", "  enable: false", "  port: 9999", "port: 8080",
    ].joined(separator: "\r\n")
    let summary = ConfigParser.parse(yaml: yaml)
    #expect(summary.dnsEnabled)
    #expect(summary.tunEnabled)
    #expect(summary.httpPort == 8080)
}

@Test func ignoresNestedMatchesAndMalformedValues() {
    let summary = ConfigParser.parse(yaml: """
        malformed without colon
        mixed-port: out of range
        port: 65536
        socks-port: -1
        external-controller: '[::]:bad'
        secret: "unterminated # quote
        external-ui: # missing value
        dns:
          override:
            enable: true
        tun:
          enable: 'true'
        unrelated:
          dns:
            enable: true
          mixed-port: 7890
        """)
    #expect(summary == MihomoConfigSummary(externalController: "[::]:bad"))
    #expect(summary.controllerBaseURL == nil)
    #expect(summary.webUIURL == nil)
}

@Test func parsesAnIndentedRootMapping() {
    let summary = ConfigParser.parse(yaml: "\u{FEFF}--- # config\n  port: 8080\n  dns:\n     enable: true\n  tun:\n     enable: false\n... # end")
    #expect(summary == MihomoConfigSummary(httpPort: 8080, dnsEnabled: true))
    #expect(ConfigParser.parse(yaml: "# empty\r\n\r\n") == MihomoConfigSummary())
}
