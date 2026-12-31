import Foundation

@MainActor
public final class CoreController: CoreControlling {
    public let preferences: MocatPreferences
    public let paths: MocatPaths
    public private(set) var status: CoreStatusSnapshot
    public var onStatusChange: ((CoreStatusSnapshot) -> Void)?

    private let systemProxy: SystemProxyManager
    private let installer: MihomoInstaller
    private let tunManager: TunPrivilegeManager
    private let subscriptionManager: SubscriptionManager

    private var subprocess: Process?
    private var subprocessID: UUID?
    private var lifecyclePipe: Pipe?
    private var runningClient: MihomoClient?
    private var runningSummary: MihomoConfigSummary?
    private var stoppingSubprocess = false
    private var lifecycleBusy = false
    private var quitting = false
    private var systemProxyEnabledByMocat = false
    private var refreshToken: UInt64 = 0
    private var lifecycleError: String?

    public init(
        preferences: MocatPreferences = MocatPreferences(),
        paths: MocatPaths = MocatPaths(),
        tunManager: TunPrivilegeManager = TunPrivilegeManager(),
        session: URLSession = .shared
    ) {
        self.preferences = preferences
        self.paths = paths
        self.systemProxy = SystemProxyManager()
        self.installer = MihomoInstaller(paths: paths, session: session)
        self.tunManager = tunManager
        self.subscriptionManager = SubscriptionManager(paths: paths, session: session)
        self.status = CoreStatusSnapshot()
    }

    // MARK: - Bootstrap & Status

    public func bootstrap() async {
        try? paths.ensureDirectoriesExist()
        let installation = await installer.detectInstallation()
        if installation != nil,
           let configURL = activeConfigFileURL(),
           FileManager.default.fileExists(atPath: configURL.path) {
            try? await startCore()
        } else {
            _ = await refreshStatus()
        }
    }

    public func handleSystemWake() async {
        guard !quitting, subprocess?.isRunning == true else { return }
        // Give macOS a moment to rebuild network interfaces after wake.
        try? await Task.sleep(for: .seconds(2))
        guard !quitting, subprocess?.isRunning == true else { return }

        if status.tunEnabled || preferences.tunEnabled {
            // Re-applying runtime config forces mihomo to re-detect outbound interface & routes.
            if let client = runningClient {
                try? await client.reloadConfig(path: paths.activeRuntimeConfigURL.path)
            }
        }
        if systemProxyEnabledByMocat, let summary = runningSummary {
            try? await systemProxy.enableProxy(
                httpPort: summary.effectiveHTTPPort,
                socksPort: summary.effectiveSOCKSPort
            )
        }
        _ = await refreshStatus(waitForController: false)
    }

    public func refreshStatus() async -> CoreStatusSnapshot {
        await refreshStatus(waitForController: false)
    }

    private func refreshStatus(waitForController: Bool) async -> CoreStatusSnapshot {
        refreshToken &+= 1
        let token = refreshToken

        let installation = await installer.detectInstallation()
        let tunAuthorized = tunManager.isAuthorized()
        let activeSub = preferences.activeSubscription
        let activeConfigURL = activeSub.map { paths.profileFileURL(id: $0.id) }

        var summary = runningSummary ?? MihomoConfigSummary()
        var configError: String?
        if runningSummary == nil,
           let activeConfigURL,
           FileManager.default.fileExists(atPath: activeConfigURL.path) {
            do {
                summary = try ConfigParser.parseFile(at: activeConfigURL.path)
            } catch {
                configError = error.localizedDescription
            }
        }

        let running = subprocess?.isRunning == true
        var version: MihomoVersion?
        var runtime: MihomoRuntimeConfig?
        var apiError: String?

        let client: MihomoClient? = runningClient ?? summary.controllerBaseURL.map {
            MihomoClient(baseURL: $0, secret: summary.secret)
        }

        if running, let client {
            async let vRes = Self.query(waitForController: waitForController) { try await client.fetchVersion() }
            async let cRes = Self.query(waitForController: waitForController) { try await client.fetchConfig() }
            let (vResult, cResult) = await (vRes, cRes)
            version = try? vResult.get()
            runtime = try? cResult.get()
            if case .failure(let err) = vResult { apiError = err.localizedDescription }
            if apiError == nil, case .failure(let err) = cResult { apiError = err.localizedDescription }
        }

        let httpPort = runtime?.mixedPort ?? runtime?.port ?? summary.effectiveHTTPPort
        let socksPort = runtime?.mixedPort ?? runtime?.socksPort ?? summary.effectiveSOCKSPort
        let proxyEnabled = await systemProxy.isProxyEnabled(expectedHTTPPort: httpPort, expectedSOCKSPort: socksPort)

        guard token == refreshToken, !quitting else { return status }

        status = CoreStatusSnapshot(
            isRunning: running,
            version: version?.version ?? installation?.version,
            mode: runtime?.mode ?? .rule,
            tunEnabled: runtime?.tunEnabled ?? false,
            systemProxyEnabled: proxyEnabled,
            tunAuthorized: tunAuthorized,
            installation: installation,
            activeSubscriptionID: activeSub?.id,
            configSummary: summary,
            lastError: lifecycleError ?? configError ?? (running ? apiError : nil)
        )
        onStatusChange?(status)
        return status
    }

    // MARK: - Core Lifecycle (Strictly starts & stops with Mocat)

    public func startCore() async throws {
        guard !lifecycleBusy, !quitting else { return }
        lifecycleBusy = true
        defer { lifecycleBusy = false }
        try await startCoreLocked()
    }

    public func stopCore() async throws {
        guard !lifecycleBusy else { return }
        lifecycleBusy = true
        defer { lifecycleBusy = false }

        await stopSubprocess()
        if systemProxyEnabledByMocat {
            try? await systemProxy.disableProxy()
            systemProxyEnabledByMocat = false
        }
        _ = await refreshStatus(waitForController: false)
    }

    public func restartCore() async throws {
        guard !lifecycleBusy, !quitting else { return }
        lifecycleBusy = true
        defer { lifecycleBusy = false }

        await stopSubprocess()
        try await startCoreLocked()
    }

    public func cleanupOnQuit() {
        quitting = true
        if let pipe = lifecyclePipe {
            try? pipe.fileHandleForWriting.close()
            lifecyclePipe = nil
        }
        if let process = subprocess, process.isRunning {
            stoppingSubprocess = true
            process.terminate()
            let deadline = Date().addingTimeInterval(2.0)
            while process.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        subprocess = nil
        subprocessID = nil
        runningClient = nil
        runningSummary = nil
        systemProxy.disableProxySyncOnQuit()
        systemProxyEnabledByMocat = false
    }

    private func startCoreLocked() async throws {
        try paths.ensureDirectoriesExist()
        guard let installation = await installer.detectInstallation() else {
            throw MocatError.binaryNotFound
        }
        guard let sourceConfigURL = activeConfigFileURL() else {
            throw MocatError.noActiveSubscription
        }
        guard FileManager.default.fileExists(atPath: sourceConfigURL.path) else {
            throw MocatError.configNotFound(sourceConfigURL.path)
        }

        if subprocess?.isRunning == true {
            _ = await refreshStatus(waitForController: false)
            return
        }

        let useElevatedTUN = tunManager.isAuthorized()
        let desiredTun = useElevatedTUN && preferences.tunEnabled
        let runtimeSummary = try writeRuntimeConfig(from: sourceConfigURL, tunEnabled: desiredTun)

        let process = Process()
        let processID = UUID()
        let logURL = paths.runtimeDirectory.appendingPathComponent("mihomo.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let logHandle = try? FileHandle(forWritingTo: logURL)
        let controlPipe: Pipe?

        if useElevatedTUN {
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: MocatPaths.systemTunRunnerPath)
            process.arguments = [
                "-d", paths.runtimeDirectory.path,
                "-f", paths.activeRuntimeConfigURL.path,
            ]
            process.standardInput = pipe
            controlPipe = pipe
        } else {
            process.executableURL = URL(fileURLWithPath: installation.path)
            process.arguments = [
                "-d", paths.runtimeDirectory.path,
                "-f", paths.activeRuntimeConfigURL.path,
            ]
            process.standardInput = FileHandle.nullDevice
            controlPipe = nil
        }

        process.currentDirectoryURL = paths.runtimeDirectory
        if let logHandle {
            process.standardOutput = logHandle
            process.standardError = logHandle
        } else {
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
        }

        stoppingSubprocess = false
        lifecycleError = nil

        process.terminationHandler = { [weak self] terminated in
            try? logHandle?.close()
            let errText = (try? String(contentsOf: logURL, encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            Task { @MainActor [weak self] in
                guard let self, self.subprocessID == processID else { return }
                self.subprocess = nil
                self.subprocessID = nil
                self.lifecyclePipe = nil
                self.runningClient = nil
                self.runningSummary = nil
                if !self.stoppingSubprocess && !self.quitting && terminated.terminationStatus != 0 {
                    let detail = (errText?.isEmpty == false) ? ": \(errText!.suffix(200))" : ""
                    self.lifecycleError = "mihomo exited (status \(terminated.terminationStatus))\(detail)"
                }
                self.stoppingSubprocess = false
                if !self.quitting {
                    _ = await self.refreshStatus(waitForController: false)
                }
            }
        }

        try process.run()
        subprocess = process
        subprocessID = processID
        lifecyclePipe = controlPipe
        runningSummary = runtimeSummary
        runningClient = runtimeSummary.controllerBaseURL.map {
            MihomoClient(baseURL: $0, secret: runtimeSummary.secret)
        }

        _ = await refreshStatus(waitForController: true)
    }

    // MARK: - Runtime Controls

    public func setSystemProxy(enabled: Bool) async throws {
        if enabled {
            let summary = currentConfigSummary()
            let httpPort = summary.effectiveHTTPPort
            let socksPort = summary.effectiveSOCKSPort
            guard httpPort != nil || socksPort != nil else {
                throw MocatError.missingProxyPort
            }
            try await systemProxy.enableProxy(httpPort: httpPort, socksPort: socksPort)
            systemProxyEnabledByMocat = true
        } else {
            try await systemProxy.disableProxy()
            systemProxyEnabledByMocat = false
        }
        _ = await refreshStatus(waitForController: false)
    }

    public func setTunMode(enabled: Bool) async throws {
        if enabled && !tunManager.isAuthorized() {
            throw MocatError.tunNotAuthorized
        }
        preferences.tunEnabled = enabled
        if let sourceURL = activeConfigFileURL(),
           FileManager.default.fileExists(atPath: sourceURL.path),
           subprocess?.isRunning == true,
           let client = runningClient {
            let summary = try writeRuntimeConfig(from: sourceURL, tunEnabled: enabled)
            runningSummary = summary
            try await client.reloadConfig(path: paths.activeRuntimeConfigURL.path)
        } else if let client = try? activeClient() {
            try await client.setTun(enabled: enabled)
        }
        _ = await refreshStatus(waitForController: false)
    }

    public func setOutboundMode(_ mode: ProxyMode) async throws {
        let client = try activeClient()
        try await client.setMode(mode)
        _ = await refreshStatus(waitForController: false)
    }

    public func webUIURL() -> URL? {
        currentConfigSummary().webUIURL
    }

    public func activeConfigFileURL() -> URL? {
        guard let active = preferences.activeSubscription else { return nil }
        return paths.profileFileURL(id: active.id)
    }

    // MARK: - Subscriptions

    public func addSubscription(name: String, url: String) async throws -> SubscriptionProfile {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try SubscriptionManager.validateURL(trimmedURL)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = SubscriptionManager.defaultName(for: trimmedURL)

        var profile = SubscriptionProfile(name: trimmedName.isEmpty ? fallbackName : trimmedName, url: trimmedURL)
        let binaryPath = await installer.detectInstallation()?.path
        let fetchResult = try await subscriptionManager.fetchAndSave(profile: profile, mihomoBinaryPath: binaryPath)

        if trimmedName.isEmpty, let suggested = fetchResult.suggestedName {
            profile.name = suggested
        }
        profile.lastUpdatedAt = Date()
        profile.lastError = nil

        var list = preferences.subscriptions
        list.append(profile)
        preferences.subscriptions = list

        if preferences.activeSubscriptionID == nil {
            preferences.activeSubscriptionID = profile.id
            if binaryPath != nil {
                try? await restartCore()
            } else {
                _ = await refreshStatus()
            }
        } else {
            _ = await refreshStatus()
        }
        return profile
    }

    public func removeSubscription(id: UUID) async throws {
        var list = preferences.subscriptions
        list.removeAll { $0.id == id }
        preferences.subscriptions = list
        subscriptionManager.deleteCachedFile(for: id)

        if preferences.activeSubscriptionID == id {
            preferences.activeSubscriptionID = list.first?.id
            if preferences.activeSubscriptionID != nil {
                if subprocess?.isRunning == true {
                    try? await restartCore()
                }
            } else {
                try? await stopCore()
            }
        }
        _ = await refreshStatus()
    }

    public func selectSubscription(id: UUID) async throws {
        guard preferences.subscriptions.contains(where: { $0.id == id }) else { return }
        let configURL = paths.profileFileURL(id: id)
        if !FileManager.default.fileExists(atPath: configURL.path) {
            preferences.activeSubscriptionID = id
            try await updateSubscription(id: id)
            return
        }

        // Capture the CURRENT running client before switching activeSubscriptionID,
        // so hot-reload talks to the live controller instead of the new profile's settings.
        let liveClient = runningClient
        preferences.activeSubscriptionID = id

        if subprocess?.isRunning == true {
            let desiredTun = tunManager.isAuthorized() && preferences.tunEnabled
            let newSummary = try writeRuntimeConfig(from: configURL, tunEnabled: desiredTun)
            let controllerChanged = (newSummary.controllerBaseURL != runningSummary?.controllerBaseURL)
                || (newSummary.secret != runningSummary?.secret)

            if !controllerChanged, let liveClient {
                do {
                    try await liveClient.reloadConfig(path: paths.activeRuntimeConfigURL.path)
                    runningSummary = newSummary
                    if systemProxyEnabledByMocat {
                        try? await systemProxy.enableProxy(
                            httpPort: newSummary.effectiveHTTPPort,
                            socksPort: newSummary.effectiveSOCKSPort
                        )
                    }
                    _ = await refreshStatus()
                    return
                } catch {
                    try await restartCore()
                    return
                }
            }
            try await restartCore()
        } else if await installer.detectInstallation() != nil {
            try await startCore()
        } else {
            _ = await refreshStatus()
        }
    }

    public func updateSubscription(id: UUID) async throws {
        guard let index = preferences.subscriptions.firstIndex(where: { $0.id == id }) else { return }
        var list = preferences.subscriptions
        let profile = list[index]
        let binaryPath = await installer.detectInstallation()?.path
        let liveClient = runningClient

        do {
            let fetchResult = try await subscriptionManager.fetchAndSave(profile: profile, mihomoBinaryPath: binaryPath)
            let savedURL = fetchResult.fileURL
            list = preferences.subscriptions
            guard let currentIdx = list.firstIndex(where: { $0.id == id }) else {
                // Profile was deleted while fetch was in flight; clean up the orphaned file.
                subscriptionManager.deleteCachedFile(for: id)
                return
            }
            list[currentIdx].lastUpdatedAt = Date()
            list[currentIdx].lastError = nil
            preferences.subscriptions = list

            if preferences.activeSubscription?.id == id {
                if subprocess?.isRunning == true {
                    let desiredTun = tunManager.isAuthorized() && preferences.tunEnabled
                    let newSummary = try writeRuntimeConfig(from: savedURL, tunEnabled: desiredTun)
                    if let liveClient {
                        do {
                            try await liveClient.reloadConfig(path: paths.activeRuntimeConfigURL.path)
                            runningSummary = newSummary
                        } catch {
                            try await restartCore()
                        }
                    } else {
                        try await restartCore()
                    }
                } else if binaryPath != nil {
                    try? await startCore()
                }
            }
            _ = await refreshStatus()
        } catch {
            list = preferences.subscriptions
            if let currentIdx = list.firstIndex(where: { $0.id == id }) {
                list[currentIdx].lastError = error.localizedDescription
                preferences.subscriptions = list
            }
            _ = await refreshStatus()
            throw error
        }
    }

    public func updateAllSubscriptions() async -> [UUID: Error] {
        var errors: [UUID: Error] = [:]
        let ids = preferences.subscriptions.map(\.id)
        for id in ids {
            do {
                try await updateSubscription(id: id)
            } catch {
                errors[id] = error
            }
        }
        return errors
    }

    // MARK: - mihomo Binary Management

    public func installMihomo(onProgress: @escaping @Sendable (String) -> Void) async throws -> MihomoInstallation {
        let installed = try await installer.install(onProgress: onProgress)
        if let configURL = activeConfigFileURL(),
           FileManager.default.fileExists(atPath: configURL.path),
           subprocess?.isRunning != true {
            try? await startCore()
        } else {
            _ = await refreshStatus()
        }
        return installed
    }

    public func checkForMihomoUpdate() async throws -> MihomoUpdateInfo {
        guard let current = await installer.detectInstallation() else {
            throw MocatError.binaryNotFound
        }
        return try await installer.checkForUpdate(current: current)
    }

    public func upgradeMihomo(onProgress: @escaping @Sendable (String) -> Void) async throws -> MihomoInstallation {
        guard let current = await installer.detectInstallation() else {
            throw MocatError.binaryNotFound
        }
        let wasRunning = subprocess?.isRunning == true
        let updated = try await installer.upgrade(current: current, onProgress: onProgress)
        if tunManager.isAuthorized() {
            // Keep the root-owned TUN core copy in sync with the upgraded binary.
            try? await tunManager.authorize(sourceBinaryPath: updated.path)
        }
        if wasRunning {
            try? await restartCore()
        } else {
            _ = await refreshStatus()
        }
        return updated
    }

    public func uninstallMihomo(onProgress: @escaping @Sendable (String) -> Void) async throws {
        guard let current = await installer.detectInstallation() else {
            throw MocatError.binaryNotFound
        }
        try? await stopCore()
        try await installer.uninstall(current: current, onProgress: onProgress)
        _ = await refreshStatus()
    }

    // MARK: - Lightweight Local TUN Privilege

    public func authorizeTUN() async throws {
        guard let installation = await installer.detectInstallation() else {
            throw MocatError.binaryNotFound
        }
        try await tunManager.authorize(sourceBinaryPath: installation.path)
        if subprocess?.isRunning == true {
            try await restartCore()
        } else {
            _ = await refreshStatus()
        }
    }

    public func revokeTUN() async throws {
        preferences.tunEnabled = false
        if status.tunEnabled, let client = runningClient {
            try? await client.setTun(enabled: false)
        }
        try await tunManager.revoke()
        if subprocess?.isRunning == true {
            try await restartCore()
        } else {
            _ = await refreshStatus()
        }
    }

    // MARK: - Private Helpers

    private func writeRuntimeConfig(from sourceURL: URL, tunEnabled: Bool) throws -> MihomoConfigSummary {
        try paths.ensureDirectoriesExist()
        let rawYAML = try String(contentsOf: sourceURL, encoding: .utf8)
        let built = RuntimeConfigBuilder.build(
            rawYAML: rawYAML,
            tunEnabled: tunEnabled,
            fallbackSecret: preferences.fallbackSecret
        )
        let targetURL = paths.activeRuntimeConfigURL
        try built.yaml.write(to: targetURL, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: targetURL.path)
        return built.summary
    }

    private func currentConfigSummary() -> MihomoConfigSummary {
        if let runningSummary {
            return runningSummary
        }
        if let url = activeConfigFileURL(),
           let parsed = try? ConfigParser.parseFile(at: url.path) {
            return parsed
        }
        return status.configSummary
    }

    private func activeClient() throws -> MihomoClient {
        if let runningClient {
            return runningClient
        }
        let summary = currentConfigSummary()
        guard let baseURL = summary.controllerBaseURL else {
            throw MocatError.missingControllerConfig
        }
        return MihomoClient(baseURL: baseURL, secret: summary.secret)
    }

    private func stopSubprocess() async {
        guard let process = subprocess, let targetID = subprocessID else { return }
        stoppingSubprocess = true
        if let pipe = lifecyclePipe {
            try? pipe.fileHandleForWriting.close()
            lifecyclePipe = nil
        }
        if process.isRunning {
            process.terminate()
            for _ in 0..<25 where process.isRunning {
                try? await Task.sleep(for: .milliseconds(100))
            }
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        // Only clear state if no newer process generation took over.
        if subprocessID == targetID {
            subprocess = nil
            subprocessID = nil
            runningClient = nil
            runningSummary = nil
        }
        stoppingSubprocess = false
    }

    private static func query<T: Sendable>(
        waitForController: Bool,
        operation: @Sendable () async throws -> T
    ) async -> Result<T, Error> {
        let attempts = waitForController ? 10 : 1
        var lastError: Error = MocatError.apiError("mihomo controller unreachable")
        for attempt in 0..<attempts {
            do {
                return .success(try await operation())
            } catch {
                lastError = error
                if attempt + 1 < attempts {
                    try? await Task.sleep(for: .milliseconds(150))
                }
            }
        }
        return .failure(lastError)
    }
}
