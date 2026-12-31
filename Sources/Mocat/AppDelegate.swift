import AppKit
import Darwin
import MocatCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coreController = CoreController()
    private let hotKeys = HotKeyManager()
    private var statusBarController: StatusBarController?
    private var settingsWindowController: SettingsWindowController?
    private var lockFileDescriptor: Int32 = -1
    private var sigtermSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard acquireSingleInstanceLock() else {
            NSApp.terminate(nil)
            return
        }

        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        sigtermSource = source

        installMainMenu()

        statusBarController = StatusBarController(controller: coreController) { [weak self] in
            self?.openSettings()
        }

        hotKeys.onPress = { [weak self] action in
            self?.handleHotKey(action)
        }
        try? hotKeys.apply(coreController.preferences.systemProxyHotKey, for: .systemProxy)
        try? hotKeys.apply(coreController.preferences.tunHotKey, for: .tunMode)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.coreController.handleSystemWake()
            }
        }

        Task { [weak self] in
            guard let self else { return }
            await self.coreController.bootstrap()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeys.stop()
        coreController.cleanupOnQuit()
        releaseSingleInstanceLock()
    }

    private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(controller: coreController, hotKeys: hotKeys)
        }
        settingsWindowController?.present()
    }

    private func handleHotKey(_ action: HotKeyActionID) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                switch action {
                case .systemProxy:
                    try await self.coreController.setSystemProxy(enabled: !self.coreController.status.systemProxyEnabled)
                case .tunMode:
                    try await self.coreController.setTunMode(enabled: !self.coreController.status.tunEnabled)
                }
            } catch MocatError.tunNotAuthorized {
                let alert = NSAlert()
                alert.alertStyle = .informational
                alert.messageText = L10n.Alert.tunRequiresAuthTitle()
                alert.informativeText = L10n.Alert.tunRequiresAuthMessage()
                alert.addButton(withTitle: L10n.Settings.authorize())
                alert.addButton(withTitle: L10n.Common.cancel())
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn {
                    self.openSettings()
                }
            } catch {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = L10n.Alert.errorTitle()
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: L10n.Common.ok())
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }

    /// Minimal Edit/Window menu so NSTextField shortcuts (⌘C/V/X/A/Z/W) work in Settings.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L10n.Menu.quit(), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func acquireSingleInstanceLock() -> Bool {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("io.github.ypjcoding.mocat", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let lockPath = dir.appendingPathComponent("instance.lock").path

        let fd = open(lockPath, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return true }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            return false
        }
        lockFileDescriptor = fd
        return true
    }

    private func releaseSingleInstanceLock() {
        if lockFileDescriptor >= 0 {
            flock(lockFileDescriptor, LOCK_UN)
            close(lockFileDescriptor)
            lockFileDescriptor = -1
        }
    }
}
