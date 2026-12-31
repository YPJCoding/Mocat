import Testing
@testable import MocatCore

@Test func smokeModels() {
    let summary = MihomoConfigSummary(mixedPort: 7890, externalController: "127.0.0.1:9090", secret: "abc")
    #expect(summary.effectiveHTTPPort == 7890)
    #expect(summary.webUIURL?.absoluteString.contains("secret=abc") == true)
}
