import Foundation

public enum ConfigParser {
    public static func parseFile(at path: String) throws -> MihomoConfigSummary {
        try parse(yaml: String(contentsOfFile: path, encoding: .utf8))
    }

    public static func parse(yaml: String) -> MihomoConfigSummary {
        let source = yaml.hasPrefix("\u{FEFF}") ? yaml.dropFirst() : yaml[...]
        let lines = source.split(whereSeparator: \.isNewline).compactMap { raw -> (indent: Int, text: Substring)? in
            let indent = raw.prefix(while: { $0 == " " }).count
            let text = raw.dropFirst(indent)
            guard let first = text.first, !first.isWhitespace, first != "#", first != "%" else { return nil }
            let marker = text.prefix(while: { !$0.isWhitespace })
            guard marker != "---", marker != "..." else { return nil }
            return (indent, text)
        }
        guard let rootIndent = lines.map(\.indent).min() else { return MihomoConfigSummary() }

        var summary = MihomoConfigSummary()
        var section: String?
        var childIndent: Int?
        for (indent, text) in lines {
            if indent == rootIndent {
                section = nil
                childIndent = nil
                guard let (key, rawValue) = mapping(text) else { continue }
                let value = scalar(rawValue)
                switch key {
                case "mixed-port": summary.mixedPort = port(value)
                case "port": summary.httpPort = port(value)
                case "socks-port": summary.socksPort = port(value)
                case "external-controller": summary.externalController = value
                case "secret": summary.secret = value
                case "external-ui": summary.externalUI = value
                case "dns", "tun":
                    if key == "dns" { summary.dnsEnabled = false } else { summary.tunEnabled = false }
                    if rawValue.isEmpty || rawValue.hasPrefix("#") { section = key }
                default: break
                }
            } else if let section {
                if childIndent == nil { childIndent = indent }
                guard indent == childIndent, let (key, rawValue) = mapping(text), key == "enable" else { continue }
                let enabled = rawValue.first?.isLetter == true && scalar(rawValue)?.lowercased() == "true"
                if section == "dns" { summary.dnsEnabled = enabled } else { summary.tunEnabled = enabled }
            }
        }
        return summary
    }

    private static func mapping(_ text: Substring) -> (String, Substring)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let tail = text[text.index(after: colon)...]
        guard tail.isEmpty || tail.first?.isWhitespace == true,
              let key = scalar(text[..<colon]), !key.isEmpty else { return nil }
        return (key, tail.drop(while: \.isWhitespace))
    }

    private static func port(_ value: String?) -> Int? {
        guard let value, let number = Int(value), (0...65535).contains(number) else { return nil }
        return number
    }

    private static func scalar(_ rawValue: Substring) -> String? {
        guard let quote = rawValue.first else { return nil }
        if quote == "'" || quote == "\"" { return quotedScalar(rawValue, quote: quote) }

        var previousWasWhitespace = true
        let end = rawValue.firstIndex { character in
            defer { previousWasWhitespace = character.isWhitespace }
            return character == "#" && previousWasWhitespace
        } ?? rawValue.endIndex
        let value = rawValue[..<end].trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, value != "~", value.lowercased() != "null" else { return nil }
        return value
    }

    private static func quotedScalar(_ rawValue: Substring, quote: Character) -> String? {
        var remaining = rawValue.dropFirst()
        var result = ""
        while let character = remaining.popFirst() {
            if character == quote {
                if quote == "'", remaining.first == "'" {
                    remaining = remaining.dropFirst()
                    result.append("'")
                    continue
                }
                guard remaining.isEmpty || remaining.first?.isWhitespace == true else { return nil }
                let trailing = remaining.drop(while: \.isWhitespace)
                return trailing.isEmpty || trailing.hasPrefix("#") ? result : nil
            }
            if quote == "\"", character == "\\" {
                guard let escaped = escape(in: &remaining) else { return nil }
                result.append(contentsOf: escaped)
            } else {
                result.append(character)
            }
        }
        return nil
    }

    private static func escape(in remaining: inout Substring) -> String? {
        guard let character = remaining.popFirst() else { return nil }
        let escapes: [Character: String] = [
            "0": "\0", "a": "\u{7}", "b": "\u{8}", "t": "\t", "\t": "\t", "n": "\n", "v": "\u{B}",
            "f": "\u{C}", "r": "\r", "e": "\u{1B}", " ": " ", "\"": "\"", "/": "/", "\\": "\\",
            "N": "\u{85}", "_": "\u{A0}", "L": "\u{2028}", "P": "\u{2029}",
        ]
        if let escaped = escapes[character] { return escaped }
        let hexLengths: [Character: Int] = ["x": 2, "u": 4, "U": 8]
        guard let length = hexLengths[character] else { return nil }
        let digits = remaining.prefix(length)
        guard digits.count == length, digits.allSatisfy(\.isHexDigit),
              let code = UInt32(digits, radix: 16), let scalar = Unicode.Scalar(code) else { return nil }
        remaining = remaining.dropFirst(length)
        return String(scalar)
    }
}
