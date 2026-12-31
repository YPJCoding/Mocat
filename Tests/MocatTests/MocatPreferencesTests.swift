import Foundation
import Testing
@testable import MocatCore

@MainActor
@Suite struct MocatPreferencesTests {
    @Test func startsEmptyAndPersistsSubscriptions() {
        let suite = "io.github.ypjcoding.mocat.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = MocatPreferences(defaults: defaults)
        #expect(prefs.subscriptions.isEmpty)
        #expect(prefs.activeSubscriptionID == nil)
        #expect(prefs.activeSubscription == nil)

        let first = SubscriptionProfile(name: "Main", url: "https://sub.example.com/1")
        let second = SubscriptionProfile(name: "Backup", url: "https://sub.example.com/2")
        prefs.subscriptions = [first, second]
        prefs.activeSubscriptionID = second.id

        let reloaded = MocatPreferences(defaults: defaults)
        #expect(reloaded.subscriptions == [first, second])
        #expect(reloaded.activeSubscription == second)

        reloaded.activeSubscriptionID = nil
        #expect(reloaded.activeSubscription == first)
    }

    @Test func persistsGlobalHotKeysAndFormatsDisplayName() {
        let suite = "io.github.ypjcoding.mocat.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = MocatPreferences(defaults: defaults)
        #expect(prefs.systemProxyHotKey == nil)
        #expect(prefs.tunHotKey == nil)

        let proxyKey = HotKeyBinding(keyCode: 35, carbonModifiers: HotKeyModifiers.option | HotKeyModifiers.command)
        let tunKey = HotKeyBinding(keyCode: 17, carbonModifiers: HotKeyModifiers.control | HotKeyModifiers.shift)
        #expect(proxyKey.displayName == "⌥⌘P")
        #expect(tunKey.displayName == "⌃⇧T")
        #expect(proxyKey.invalidReason == nil)
        #expect(HotKeyBinding(keyCode: 35, carbonModifiers: 0).invalidReason == .bareKey)
        #expect(HotKeyBinding(keyCode: 35, carbonModifiers: HotKeyModifiers.shift).invalidReason == .shiftOnly)

        prefs.systemProxyHotKey = proxyKey
        prefs.tunHotKey = tunKey

        let reloaded = MocatPreferences(defaults: defaults)
        #expect(reloaded.systemProxyHotKey == proxyKey)
        #expect(reloaded.tunHotKey == tunKey)

        reloaded.tunHotKey = nil
        #expect(reloaded.tunHotKey == nil)
    }
}
