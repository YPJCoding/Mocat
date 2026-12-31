import Foundation

@MainActor
public protocol CoreControlling: AnyObject {
    var preferences: MocatPreferences { get }
    var paths: MocatPaths { get }
    var status: CoreStatusSnapshot { get }
    var onStatusChange: ((CoreStatusSnapshot) -> Void)? { get set }

    func bootstrap() async
    func refreshStatus() async -> CoreStatusSnapshot

    // Core lifecycle (strictly starts/stops with Mocat)
    func startCore() async throws
    func stopCore() async throws
    func restartCore() async throws

    // Runtime controls
    func setSystemProxy(enabled: Bool) async throws
    func setTunMode(enabled: Bool) async throws
    func setOutboundMode(_ mode: ProxyMode) async throws
    func webUIURL() -> URL?
    func activeConfigFileURL() -> URL?

    // Subscriptions
    func addSubscription(name: String, url: String) async throws -> SubscriptionProfile
    func removeSubscription(id: UUID) async throws
    func selectSubscription(id: UUID) async throws
    func updateSubscription(id: UUID) async throws
    func updateAllSubscriptions() async -> [UUID: Error]

    // mihomo binary management
    func installMihomo(onProgress: @escaping @Sendable (String) -> Void) async throws -> MihomoInstallation
    func checkForMihomoUpdate() async throws -> MihomoUpdateInfo
    func upgradeMihomo(onProgress: @escaping @Sendable (String) -> Void) async throws -> MihomoInstallation
    func uninstallMihomo(onProgress: @escaping @Sendable (String) -> Void) async throws

    // Lightweight local TUN privilege
    func authorizeTUN() async throws
    func revokeTUN() async throws

    func cleanupOnQuit()
}
