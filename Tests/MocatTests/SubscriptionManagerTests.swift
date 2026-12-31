import Foundation
import Testing
@testable import MocatCore

@Test func validatesSubscriptionURLAndDerivesDefaultName() throws {
    #expect(SubscriptionManager.defaultName(for: "https://sub.example.com/api/v1?token=1") == "example")
    #expect(SubscriptionManager.defaultName(for: "https://subboost.ypjcoding.com/api/config.yaml") == "subboost")
    #expect(SubscriptionManager.defaultName(for: "https://www.myvpn.io/sub") == "myvpn")
    #expect(SubscriptionManager.defaultName(for: "not a url") == "Subscription")

    #expect(SubscriptionManager.extractFilename(fromContentDisposition: "attachment; filename=\"MyAirport.yaml\"") == "MyAirport")
    #expect(SubscriptionManager.extractFilename(fromContentDisposition: "attachment; filename*=UTF-8''%E4%B8%BB%E5%8A%9B%E6%9C%BA%E5%9C%BA.yaml") == "主力机场")
    #expect(SubscriptionManager.extractFilename(fromContentDisposition: "attachment; filename=\"config.yaml\"") == nil)

    let valid = try SubscriptionManager.validateURL("https://sub.example.com/clash.yaml")
    #expect(valid.host == "sub.example.com")

    #expect(throws: MocatError.self) {
        _ = try SubscriptionManager.validateURL("ftp://example.com/sub")
    }
    #expect(throws: MocatError.self) {
        _ = try SubscriptionManager.validateURL("   ")
    }
}

@Test func buildsSafeTunPrivilegeScript() {
    let script = TunPrivilegeManager.authorizeShellScript(
        bundledRunnerPath: "/Applications/Mocat.app/Contents/Helpers/mocat-tun-runner",
        mihomoBinaryPath: "/opt/homebrew/bin/mihomo"
    )
    #expect(script.contains("/Library/Application Support/Mocat/core"))
    #expect(script.contains("/bin/cp -f '/opt/homebrew/bin/mihomo'"))
    #expect(script.contains("/bin/cp -f '/Applications/Mocat.app/Contents/Helpers/mocat-tun-runner'"))
    #expect(script.contains("/usr/sbin/chown root:wheel"))
    #expect(script.contains("/bin/chmod 4755"))
    #expect(script.contains("/bin/chmod 755"))
}

@Test func buildsLoopbackHardenedRuntimeConfig() {
    let raw = """
    mixed-port: 7897
    external-controller: 0.0.0.0:9090
    tun:
      enable: false
      stack: mixed
    """
    let result = RuntimeConfigBuilder.build(rawYAML: raw, tunEnabled: true, fallbackSecret: "rand123")
    #expect(result.summary.externalController == "127.0.0.1:9090")
    #expect(result.summary.secret == nil)
    #expect(result.summary.tunEnabled == true)
    #expect(result.summary.dnsEnabled == true)
    #expect(result.yaml.contains("dns-mode: native"))

    let noController = "mixed-port: 7897\n"
    let injected = RuntimeConfigBuilder.build(rawYAML: noController, tunEnabled: false, fallbackSecret: "rand123")
    #expect(injected.summary.externalController == "127.0.0.1:9090")
    #expect(injected.summary.secret == "rand123")
}
