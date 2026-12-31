import AppKit
import MocatCore

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let controller: any CoreControlling
    private let onOpenSettings: () -> Void
    private let statusItem: NSStatusItem
    private let menu: NSMenu

    private var refreshToken: UInt64 = 0

    private let systemProxyItem: NSMenuItem
    private let tunModeItem: NSMenuItem
    private let subscriptionsMenu: NSMenu
    private let subscriptionsParentItem: NSMenuItem
    private let openWebUIItem: NSMenuItem
    private let settingsItem: NSMenuItem
    private let startOrRestartItem: NSMenuItem
    private let stopCoreItem: NSMenuItem
    private let quitItem: NSMenuItem

    init(controller: any CoreControlling, onOpenSettings: @escaping () -> Void) {
        self.controller = controller
        self.onOpenSettings = onOpenSettings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu()

        self.systemProxyItem = NSMenuItem(title: L10n.Menu.systemProxy(), action: nil, keyEquivalent: "")
        self.tunModeItem = NSMenuItem(title: L10n.Menu.tunMode(), action: nil, keyEquivalent: "")
        self.subscriptionsMenu = NSMenu(title: L10n.Menu.subscriptions())
        self.subscriptionsParentItem = NSMenuItem(title: L10n.Menu.subscriptions(), action: nil, keyEquivalent: "")
        self.openWebUIItem = NSMenuItem(title: L10n.Menu.openWebUI(), action: nil, keyEquivalent: "o")
        self.settingsItem = NSMenuItem(title: L10n.Menu.settings(), action: nil, keyEquivalent: ",")
        self.startOrRestartItem = NSMenuItem(title: L10n.Menu.startCore(), action: nil, keyEquivalent: "")
        self.stopCoreItem = NSMenuItem(title: L10n.Menu.stopCore(), action: nil, keyEquivalent: "")
        self.quitItem = NSMenuItem(title: L10n.Menu.quit(), action: nil, keyEquivalent: "q")

        super.init()

        setupMenu()
        controller.onStatusChange = { [weak self] snapshot in
            self?.apply(snapshot)
        }
        apply(controller.status)
    }

    private func setupMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        systemProxyItem.target = self
        systemProxyItem.action = #selector(toggleSystemProxy)
        menu.addItem(systemProxyItem)

        tunModeItem.target = self
        tunModeItem.action = #selector(toggleTunMode)
        menu.addItem(tunModeItem)

        menu.addItem(.separator())

        subscriptionsParentItem.submenu = subscriptionsMenu
        menu.addItem(subscriptionsParentItem)

        openWebUIItem.target = self
        openWebUIItem.action = #selector(openWebUI)
        menu.addItem(openWebUIItem)

        menu.addItem(.separator())

        settingsItem.target = self
        settingsItem.action = #selector(openSettings)
        menu.addItem(settingsItem)

        startOrRestartItem.target = self
        startOrRestartItem.action = #selector(startOrRestartCore)
        menu.addItem(startOrRestartItem)

        stopCoreItem.target = self
        stopCoreItem.action = #selector(stopCore)
        menu.addItem(stopCoreItem)

        quitItem.target = self
        quitItem.action = #selector(quitApp)
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func apply(_ snapshot: CoreStatusSnapshot) {
        if let button = statusItem.button {
            button.image = MocatIcon.menuBarImage(
                isRunning: snapshot.isRunning,
                systemProxyEnabled: snapshot.systemProxyEnabled,
                tunEnabled: snapshot.tunEnabled
            )
            button.toolTip = snapshot.isRunning
                ? L10n.Menu.running(snapshot.version)
                : L10n.Menu.stopped()
        }

        systemProxyItem.state = snapshot.systemProxyEnabled ? .on : .off
        systemProxyItem.isEnabled = snapshot.isRunning || snapshot.systemProxyEnabled

        tunModeItem.state = snapshot.tunEnabled ? .on : .off
        tunModeItem.isEnabled = snapshot.isRunning

        rebuildSubscriptionsSubmenu(activeID: snapshot.activeSubscriptionID)

        openWebUIItem.isEnabled = snapshot.isRunning

        startOrRestartItem.title = snapshot.isRunning ? L10n.Menu.restartCore() : L10n.Menu.startCore()
        startOrRestartItem.isEnabled = true

        stopCoreItem.isHidden = !snapshot.isRunning
        stopCoreItem.isEnabled = snapshot.isRunning
    }

    private func rebuildSubscriptionsSubmenu(activeID: UUID?) {
        subscriptionsMenu.removeAllItems()
        let profiles = controller.preferences.subscriptions
        if profiles.isEmpty {
            let empty = NSMenuItem(title: L10n.Menu.noSubscriptions(), action: #selector(openSettings), keyEquivalent: "")
            empty.target = self
            subscriptionsMenu.addItem(empty)
            return
        }
        for profile in profiles {
            let item = NSMenuItem(title: profile.name, action: #selector(selectSubscription(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = profile.id.uuidString
            item.state = (profile.id == activeID) ? .on : .off
            subscriptionsMenu.addItem(item)
        }
    }

    // MARK: - NSMenuDelegate (zero-polling: refresh only on menu open)

    func menuWillOpen(_ menu: NSMenu) {
        refreshToken &+= 1
        let token = refreshToken
        Task { [weak self] in
            guard let self else { return }
            let snapshot = await self.controller.refreshStatus()
            guard self.refreshToken == token else { return }
            self.apply(snapshot)
        }
    }

    // MARK: - Actions

    @objc private func toggleSystemProxy() {
        let targetState = !controller.status.systemProxyEnabled
        runAction {
            try await self.controller.setSystemProxy(enabled: targetState)
        }
    }

    @objc private func toggleTunMode() {
        let targetState = !controller.status.tunEnabled
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.controller.setTunMode(enabled: targetState)
            } catch MocatError.tunNotAuthorized {
                self.promptAuthorizeTUN()
            } catch {
                self.presentError(error)
            }
        }
    }

    @objc private func selectSubscription(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let id = UUID(uuidString: raw) else { return }
        runAction {
            try await self.controller.selectSubscription(id: id)
        }
    }

    @objc private func openWebUI() {
        guard let url = controller.webUIURL() else {
            presentError(MocatError.missingControllerConfig)
            return
        }
        NSWorkspace.shared.open(url)
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    @objc private func startOrRestartCore() {
        let running = controller.status.isRunning
        runAction {
            if running {
                try await self.controller.restartCore()
            } else {
                try await self.controller.startCore()
            }
        }
    }

    @objc private func stopCore() {
        runAction {
            try await self.controller.stopCore()
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Helpers

    private func runAction(_ operation: @escaping @MainActor () async throws -> Void) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await operation()
            } catch MocatError.cancelled {
                // Silent on user cancel.
            } catch {
                self.presentError(error)
            }
        }
    }

    private func promptAuthorizeTUN() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.Alert.tunRequiresAuthTitle()
        alert.informativeText = L10n.Alert.tunRequiresAuthMessage()
        alert.addButton(withTitle: L10n.Alert.authorizeNow())
        alert.addButton(withTitle: L10n.Alert.cancel())

        if alert.runModal() == .alertFirstButtonReturn {
            runAction {
                try await self.controller.authorizeTUN()
                try await self.controller.setTunMode(enabled: true)
            }
        }
    }

    private func presentError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.Alert.errorTitle()
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: L10n.Alert.ok())
        alert.runModal()
    }
}
