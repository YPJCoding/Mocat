import AppKit
import Observation
import ServiceManagement
import MocatCore

@MainActor
@Observable
final class SettingsModel {
    static let authorProfileURL = URL(string: "https://github.com/YPJCoding")!
    static let repositoryURL = URL(string: "https://github.com/YPJCoding/Mocat")!

    private let controller: any CoreControlling
    private let hotKeys: HotKeyManager
    weak var window: NSWindow?

    // MARK: Login Item
    var isLaunchAtLoginOn = false
    var needsLoginApproval = false
    var isUpdatingLoginItem = false

    // MARK: Global Shortcuts
    var systemProxyHotKey: HotKeyBinding?
    var tunHotKey: HotKeyBinding?

    // MARK: mihomo Core
    var installation: MihomoInstallation?
    var isCoreBusy = false
    var coreProgressText: String?
    var isUpToDate = false
    var availableUpdate: MihomoUpdateInfo?

    // MARK: TUN Permission
    var isTunAuthorized = false
    var isUpdatingTun = false

    // MARK: Subscriptions
    var subscriptions: [SubscriptionProfile] = []
    var activeSubscriptionID: UUID?
    var selectedSubscriptionID: UUID?
    var updatingSubscriptionIDs: Set<UUID> = []

    // MARK: Add Subscription Sheet
    var isShowingAddSheet = false
    var isAddingSubscription = false
    var addSheetName = ""
    var addSheetURL = ""
    var addSheetError: String?

    private var activeTasks: [Task<Void, Never>] = []
    private var upToDateResetTask: Task<Void, Never>?

    init(controller: any CoreControlling, hotKeys: HotKeyManager) {
        self.controller = controller
        self.hotKeys = hotKeys
        self.systemProxyHotKey = controller.preferences.systemProxyHotKey
        self.tunHotKey = controller.preferences.tunHotKey
    }

    func refreshAll() {
        refreshLoginItem()
        syncFromController()
        let task = Task { [weak self] in
            guard let self else { return }
            _ = await self.controller.refreshStatus()
            self.syncFromController()
        }
        activeTasks.append(task)
    }

    func handleWindowDidBecomeKey() {
        refreshLoginItem()
        syncFromController()
    }

    func cancelTasks() {
        upToDateResetTask?.cancel()
        upToDateResetTask = nil
        for task in activeTasks {
            task.cancel()
        }
        activeTasks.removeAll()
    }

    func syncFromController() {
        let snapshot = controller.status
        installation = snapshot.installation
        isTunAuthorized = snapshot.tunAuthorized
        subscriptions = controller.preferences.subscriptions
        activeSubscriptionID = controller.preferences.activeSubscription?.id
        systemProxyHotKey = controller.preferences.systemProxyHotKey
        tunHotKey = controller.preferences.tunHotKey
        if let selected = selectedSubscriptionID,
           !subscriptions.contains(where: { $0.id == selected }) {
            selectedSubscriptionID = activeSubscriptionID ?? subscriptions.first?.id
        } else if selectedSubscriptionID == nil {
            selectedSubscriptionID = activeSubscriptionID ?? subscriptions.first?.id
        }
    }

    // MARK: - Login Item (Loupe pattern)

    func refreshLoginItem() {
        let status = SMAppService.mainApp.status
        isLaunchAtLoginOn = (status == .enabled || status == .requiresApproval)
        needsLoginApproval = (status == .requiresApproval)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard !isUpdatingLoginItem else { return }
        isUpdatingLoginItem = true
        defer {
            isUpdatingLoginItem = false
            refreshLoginItem()
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Leave state synced with actual SMAppService status.
        }
    }

    func openLoginItemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    // MARK: - Global Shortcuts

    func commitShortcut(_ binding: HotKeyBinding, for action: HotKeyActionID) -> String? {
        do {
            try hotKeys.apply(binding, for: action)
            switch action {
            case .systemProxy:
                controller.preferences.systemProxyHotKey = binding.normalized
                systemProxyHotKey = binding.normalized
            case .tunMode:
                controller.preferences.tunHotKey = binding.normalized
                tunHotKey = binding.normalized
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func clearShortcut(for action: HotKeyActionID) {
        hotKeys.clear(action)
        switch action {
        case .systemProxy:
            controller.preferences.systemProxyHotKey = nil
            systemProxyHotKey = nil
        case .tunMode:
            controller.preferences.tunHotKey = nil
            tunHotKey = nil
        }
    }

    // MARK: - mihomo Core Actions

    func installMihomo() {
        guard !isCoreBusy else { return }
        isCoreBusy = true
        isUpToDate = false
        availableUpdate = nil
        coreProgressText = L10n.Settings.installingViaHomebrew()

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isCoreBusy = false
                self.coreProgressText = nil
                self.syncFromController()
            }
            do {
                let installed = try await self.controller.installMihomo { [weak self] step in
                    Task { @MainActor [weak self] in
                        self?.coreProgressText = step
                    }
                }
                self.installation = installed
            } catch {
                self.presentError(error.localizedDescription)
            }
        }
        activeTasks.append(task)
    }

    func checkForMihomoUpdate() {
        guard !isCoreBusy else { return }
        isCoreBusy = true
        isUpToDate = false
        coreProgressText = L10n.Settings.checking()

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isCoreBusy = false
                self.coreProgressText = nil
                self.syncFromController()
            }
            do {
                let info = try await self.controller.checkForMihomoUpdate()
                if info.hasUpdate {
                    self.availableUpdate = info
                    self.isUpToDate = false
                } else {
                    self.availableUpdate = nil
                    self.markUpToDateBriefly()
                }
            } catch {
                self.presentError(error.localizedDescription)
            }
        }
        activeTasks.append(task)
    }

    func upgradeMihomo() {
        guard !isCoreBusy else { return }
        isCoreBusy = true
        isUpToDate = false
        coreProgressText = L10n.Settings.upgradingViaHomebrew()

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isCoreBusy = false
                self.coreProgressText = nil
                self.syncFromController()
            }
            do {
                let updated = try await self.controller.upgradeMihomo { [weak self] step in
                    Task { @MainActor [weak self] in
                        self?.coreProgressText = step
                    }
                }
                self.installation = updated
                self.availableUpdate = nil
                self.markUpToDateBriefly()
            } catch {
                self.presentError(error.localizedDescription)
            }
        }
        activeTasks.append(task)
    }

    func uninstallMihomo() {
        guard !isCoreBusy, let installation else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.Settings.uninstallConfirmTitle()
        alert.informativeText = L10n.Settings.uninstallConfirmMessage(installation.source)
        alert.addButton(withTitle: L10n.Settings.uninstall())
        alert.addButton(withTitle: L10n.Common.cancel())
        alert.buttons.first?.hasDestructiveAction = true

        guard alert.runModal() == .alertFirstButtonReturn else { return }

        isCoreBusy = true
        isUpToDate = false
        availableUpdate = nil
        coreProgressText = L10n.Settings.uninstalling()

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isCoreBusy = false
                self.coreProgressText = nil
                self.syncFromController()
            }
            do {
                try await self.controller.uninstallMihomo { [weak self] step in
                    Task { @MainActor [weak self] in
                        self?.coreProgressText = step
                    }
                }
                self.installation = nil
            } catch {
                self.presentError(error.localizedDescription)
            }
        }
        activeTasks.append(task)
    }

    // MARK: - TUN Permission

    func toggleTunAuthorization() {
        guard !isUpdatingTun else { return }
        isUpdatingTun = true
        let currentlyAuthorized = isTunAuthorized

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isUpdatingTun = false
                self.syncFromController()
            }
            do {
                if currentlyAuthorized {
                    try await self.controller.revokeTUN()
                } else {
                    try await self.controller.authorizeTUN()
                }
            } catch MocatError.cancelled {
                // Silent on user cancel.
            } catch {
                self.presentError(error.localizedDescription)
            }
        }
        activeTasks.append(task)
    }

    private func markUpToDateBriefly() {
        upToDateResetTask?.cancel()
        isUpToDate = true
        upToDateResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.isUpToDate = false
        }
    }

    private func presentError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.Alert.errorTitle()
        alert.informativeText = message
        alert.addButton(withTitle: L10n.Common.ok())
        alert.runModal()
    }

    // MARK: - Subscriptions

    func openAddSubscriptionSheet() {
        addSheetName = ""
        addSheetURL = ""
        addSheetError = nil
        isAddingSubscription = false
        isShowingAddSheet = true
    }

    func addSubscription(name: String, url: String) {
        guard !isAddingSubscription else { return }
        isAddingSubscription = true
        addSheetError = nil

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isAddingSubscription = false
                self.syncFromController()
            }
            do {
                let added = try await self.controller.addSubscription(name: name, url: url)
                self.selectedSubscriptionID = added.id
                self.isShowingAddSheet = false
            } catch {
                self.addSheetError = error.localizedDescription
            }
        }
        activeTasks.append(task)
    }

    func selectSubscriptionRow(_ id: UUID?) {
        selectedSubscriptionID = id
    }

    func activateSubscription(_ id: UUID) {
        let task = Task { [weak self] in
            guard let self else { return }
            self.updatingSubscriptionIDs.insert(id)
            defer {
                self.updatingSubscriptionIDs.remove(id)
                self.syncFromController()
            }
            do {
                try await self.controller.selectSubscription(id: id)
            } catch {
                // Error recorded on profile or status.
            }
        }
        activeTasks.append(task)
    }

    func removeSelectedSubscription() {
        guard let id = selectedSubscriptionID else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            try? await self.controller.removeSubscription(id: id)
            self.syncFromController()
        }
        activeTasks.append(task)
    }

    func updateSelectedSubscription() {
        guard let id = selectedSubscriptionID, !updatingSubscriptionIDs.contains(id) else { return }
        updatingSubscriptionIDs.insert(id)
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.updatingSubscriptionIDs.remove(id)
                self.syncFromController()
            }
            try? await self.controller.updateSubscription(id: id)
        }
        activeTasks.append(task)
    }

    func updateAllSubscriptions() {
        let ids = subscriptions.map(\.id)
        guard !ids.isEmpty else { return }
        for id in ids { updatingSubscriptionIDs.insert(id) }
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                for id in ids { self.updatingSubscriptionIDs.remove(id) }
                self.syncFromController()
            }
            _ = await self.controller.updateAllSubscriptions()
        }
        activeTasks.append(task)
    }

    func editActiveConfig() {
        guard let url = controller.activeConfigFileURL(),
              FileManager.default.fileExists(atPath: url.path) else { return }
        NSWorkspace.shared.open(url)
    }

    func revealProfilesFolder() {
        try? controller.paths.ensureDirectoriesExist()
        NSWorkspace.shared.open(controller.paths.profilesDirectory)
    }
}
