import Foundation
import Testing
@testable import MocatCore

@MainActor
@Suite struct CoreControllerTests {
    @Test func startsWithoutSubscriptionsOrBinaryGracefully() async throws {
        let suite = "io.github.ypjcoding.mocat.ctrl.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("mocat-test-\(UUID().uuidString)", isDirectory: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: tempRoot)
        }

        let prefs = MocatPreferences(defaults: defaults)
        let paths = MocatPaths(rootDirectory: tempRoot)
        let controller = CoreController(preferences: prefs, paths: paths)

        await controller.bootstrap()
        #expect(controller.status.isRunning == false)
        #expect(controller.status.activeSubscriptionID == nil)
        #expect(controller.webUIURL() == nil)
    }

    @Test func rejectsTunWhenUnauthorized() async throws {
        let suite = "io.github.ypjcoding.mocat.ctrl.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("mocat-test-\(UUID().uuidString)", isDirectory: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: tempRoot)
        }

        let isolatedTun = TunPrivilegeManager(
            coreDirectory: tempRoot.appendingPathComponent("core").path,
            runnerPath: tempRoot.appendingPathComponent("core/mocat-tun-runner").path,
            mihomoPath: tempRoot.appendingPathComponent("core/mihomo").path
        )
        let controller = CoreController(
            preferences: MocatPreferences(defaults: defaults),
            paths: MocatPaths(rootDirectory: tempRoot),
            tunManager: isolatedTun
        )
        await #expect(throws: MocatError.self) {
            try await controller.setTunMode(enabled: true)
        }
    }
}
