import Foundation

/// Builds a clean runtime YAML file from an immutable subscription profile:
/// - Keeps the original subscription file untouched.
/// - Tightens wildcard `external-controller` (`0.0.0.0:9090` / `:9090`) to `127.0.0.1:<port>`
///   (and injects `127.0.0.1:9090` if missing).
/// - Applies Mocat's persisted `tunEnabled` toggle and sets `dns-mode: native` when TUN is enabled,
///   injecting a minimal `dns` block only if the subscription omits `dns.enable: true`.
public enum RuntimeConfigBuilder {
    public static func build(
        rawYAML: String,
        tunEnabled: Bool,
        fallbackSecret: String
    ) -> (yaml: String, summary: MihomoConfigSummary) {
        let original = ConfigParser.parse(yaml: rawYAML)
        let lines = rawYAML
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        var output: [String] = []
        var sawController = false
        var sawSecret = false
        var inTunSection = false
        var tunSectionIndent = 0
        var sawTunEnable = false
        var sawTunDNSMode = false

        let targetController: String = {
            if let (_, port) = original.controllerHostPort {
                return "127.0.0.1:\(port)"
            }
            return "127.0.0.1:9090"
        }()

        func finishTunSectionIfNeeded() {
            guard inTunSection else { return }
            let childIndent = String(repeating: " ", count: tunSectionIndent + 2)
            if !sawTunEnable {
                output.append("\(childIndent)enable: \(tunEnabled ? "true" : "false")")
            }
            if tunEnabled && !sawTunDNSMode {
                output.append("\(childIndent)dns-mode: native")
            }
            inTunSection = false
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count

            if inTunSection && !trimmed.isEmpty && !trimmed.hasPrefix("#") && indent <= tunSectionIndent {
                finishTunSectionIfNeeded()
            }

            if inTunSection {
                if trimmed.hasPrefix("enable:") {
                    sawTunEnable = true
                    let prefix = String(line.prefix(indent))
                    output.append("\(prefix)enable: \(tunEnabled ? "true" : "false")")
                    continue
                }
                if trimmed.hasPrefix("dns-mode:") {
                    sawTunDNSMode = true
                }
                output.append(line)
                continue
            }

            if indent == 0 {
                if trimmed.hasPrefix("external-controller:") {
                    sawController = true
                    output.append("external-controller: \"\(targetController)\"")
                    continue
                }
                if trimmed.hasPrefix("secret:") {
                    sawSecret = true
                    output.append(line)
                    continue
                }
                if trimmed == "tun:" || trimmed.hasPrefix("tun: #") {
                    inTunSection = true
                    tunSectionIndent = indent
                    sawTunEnable = false
                    sawTunDNSMode = false
                    output.append(line)
                    continue
                }
            }

            output.append(line)
        }

        finishTunSectionIfNeeded()

        if !sawController {
            output.append("")
            output.append("external-controller: \"\(targetController)\"")
            if !sawSecret && !fallbackSecret.isEmpty {
                output.append("secret: \"\(fallbackSecret)\"")
            }
        }
        if !original.tunEnabled && tunEnabled && !lines.contains(where: { $0.trimmingCharacters(in: .whitespaces) == "tun:" }) {
            output.append("")
            output.append("tun:")
            output.append("  enable: true")
            output.append("  stack: mixed")
            output.append("  auto-route: true")
            output.append("  auto-detect-interface: true")
            output.append("  dns-mode: native")
        }
        if tunEnabled && !original.dnsEnabled {
            output.append("")
            output.append("dns:")
            output.append("  enable: true")
            output.append("  enhanced-mode: fake-ip")
            output.append("  nameserver:")
            output.append("    - 223.5.5.5")
            output.append("    - 119.29.29.29")
        }

        let merged = output.joined(separator: "\n") + "\n"
        return (merged, ConfigParser.parse(yaml: merged))
    }
}
