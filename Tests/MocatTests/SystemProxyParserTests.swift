import Testing
@testable import MocatCore

@Test func listsOnlyEnabledNetworkServices() {
    let output = [
        "An asterisk (*) denotes that a network service is disabled.",
        "Wi-Fi", "*Bluetooth PAN", " USB 10/100/1000 LAN ", "* Thunderbolt Bridge", "", "Office VPN",
    ].joined(separator: "\r\n")
    #expect(SystemProxyManager.parseNetworkServices(output) == ["Wi-Fi", "USB 10/100/1000 LAN", "Office VPN"])
    #expect(SystemProxyManager.parseNetworkServices("*Ethernet\n\n").isEmpty)
}

@Test func parsesEnabledWebProxy() {
    let output = """
        Enabled: Yes
        Server: 127.0.0.1
        Port: 7890
        Authenticated Proxy Enabled: 0
        """
    #expect(SystemProxyManager.parseProxySettings(output) == .init(enabled: true, server: "127.0.0.1", port: 7890))
}

@Test func parsesDisabledSocksProxyAndKeepsSavedEndpoint() {
    let output = "  Enabled: No\r\nServer: ::1\r\nPort: 1080\r\nAuthenticated Proxy Enabled: 0"
    #expect(SystemProxyManager.parseProxySettings(output) == .init(enabled: false, server: "::1", port: 1080))
}

@Test func toleratesBlankAndMalformedProxyFields() {
    let output = "Enabled: unknown\nServer: \nPort: not a number\nno separator"
    #expect(SystemProxyManager.parseProxySettings(output) == .init())
}
