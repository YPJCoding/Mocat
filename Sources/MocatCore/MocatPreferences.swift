import Foundation

@MainActor
public final class MocatPreferences {
    private enum Key {
        static let subscriptions = "mocat.subscriptions.v1"
        static let activeSubscriptionID = "mocat.activeSubscriptionID.v1"
        static let tunEnabled = "mocat.tunEnabled.v1"
        static let fallbackSecret = "mocat.fallbackSecret.v1"
        static let systemProxyHotKey = "mocat.systemProxyHotKey.v1"
        static let tunHotKey = "mocat.tunHotKey.v1"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var subscriptions: [SubscriptionProfile] {
        get {
            guard let data = defaults.data(forKey: Key.subscriptions),
                  let decoded = try? decoder.decode([SubscriptionProfile].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            if let data = try? encoder.encode(newValue) {
                defaults.set(data, forKey: Key.subscriptions)
            }
        }
    }

    public var activeSubscriptionID: UUID? {
        get {
            guard let raw = defaults.string(forKey: Key.activeSubscriptionID) else { return nil }
            return UUID(uuidString: raw)
        }
        set {
            if let newValue {
                defaults.set(newValue.uuidString, forKey: Key.activeSubscriptionID)
            } else {
                defaults.removeObject(forKey: Key.activeSubscriptionID)
            }
        }
    }

    public var activeSubscription: SubscriptionProfile? {
        let all = subscriptions
        if let id = activeSubscriptionID, let match = all.first(where: { $0.id == id }) {
            return match
        }
        return all.first
    }

    public var tunEnabled: Bool {
        get { defaults.bool(forKey: Key.tunEnabled) }
        set { defaults.set(newValue, forKey: Key.tunEnabled) }
    }

    public var fallbackSecret: String {
        if let existing = defaults.string(forKey: Key.fallbackSecret), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(generated, forKey: Key.fallbackSecret)
        return generated
    }

    public var systemProxyHotKey: HotKeyBinding? {
        get {
            guard let data = defaults.data(forKey: Key.systemProxyHotKey) else { return nil }
            return try? JSONDecoder().decode(HotKeyBinding.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue.normalized) {
                defaults.set(data, forKey: Key.systemProxyHotKey)
            } else {
                defaults.removeObject(forKey: Key.systemProxyHotKey)
            }
        }
    }

    public var tunHotKey: HotKeyBinding? {
        get {
            guard let data = defaults.data(forKey: Key.tunHotKey) else { return nil }
            return try? JSONDecoder().decode(HotKeyBinding.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue.normalized) {
                defaults.set(data, forKey: Key.tunHotKey)
            } else {
                defaults.removeObject(forKey: Key.tunHotKey)
            }
        }
    }
}
