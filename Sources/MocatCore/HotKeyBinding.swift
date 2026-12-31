import Foundation

/// A generic, codable keyboard shortcut binding mapped directly onto Carbon `RegisterEventHotKey`.
public struct HotKeyBinding: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }
}

/// Framework-free Carbon modifier bitmasks so `MocatCore` does not import Carbon.
public enum HotKeyModifiers {
    public static let command: UInt32 = 0x0100
    public static let shift: UInt32 = 0x0200
    public static let option: UInt32 = 0x0800
    public static let control: UInt32 = 0x1000
}

public extension HotKeyBinding {
    static let supportedModifiers: UInt32 = HotKeyModifiers.command
        | HotKeyModifiers.shift
        | HotKeyModifiers.option
        | HotKeyModifiers.control

    enum InvalidReason: Equatable, Sendable {
        case bareKey
        case shiftOnly
    }

    var normalized: HotKeyBinding {
        HotKeyBinding(keyCode: keyCode, carbonModifiers: carbonModifiers & Self.supportedModifiers)
    }

    var invalidReason: InvalidReason? {
        let modifiers = carbonModifiers & Self.supportedModifiers
        if modifiers == 0 { return .bareKey }
        if modifiers == HotKeyModifiers.shift { return .shiftOnly }
        return nil
    }

    func conflicts(with other: HotKeyBinding) -> Bool {
        keyCode == other.keyCode && normalized.carbonModifiers == other.normalized.carbonModifiers
    }

    var displayName: String {
        var result = ""
        if carbonModifiers & HotKeyModifiers.control != 0 { result += "⌃" }
        if carbonModifiers & HotKeyModifiers.option != 0 { result += "⌥" }
        if carbonModifiers & HotKeyModifiers.shift != 0 { result += "⇧" }
        if carbonModifiers & HotKeyModifiers.command != 0 { result += "⌘" }
        result += Self.keyDisplayName(for: keyCode)
        return result
    }

    static func keyDisplayName(for keyCode: UInt32) -> String {
        ansiKeyNames[keyCode] ?? "Key \(keyCode)"
    }

    private static let ansiKeyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/",
        45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete", 53: "Esc",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11",
        109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1"
    ]
}
