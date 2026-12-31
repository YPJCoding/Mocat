import AppKit
import SwiftUI
import MocatCore

/// Hosts the SwiftUI Settings tabs inside an AppKit `NSTabViewController` (`.toolbar` style)
/// with a fixed content size — matching Loupe's native macOS Settings window.
/// Tears down the model and SwiftUI tree on close so zero SwiftUI memory remains resident.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let contentSize = NSSize(width: 480, height: 400)

    private let controller: any CoreControlling
    private let hotKeys: HotKeyManager
    private var model: SettingsModel?
    private var tabViewController: NSTabViewController?

    init(controller: any CoreControlling, hotKeys: HotKeyManager) {
        self.controller = controller
        self.hotKeys = hotKeys
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        let isFirstPresentation = (window == nil)
        if isFirstPresentation {
            window = makeWindow()
        }
        guard let window else { return }
        model?.refreshAll()
        if isFirstPresentation {
            window.setContentSize(Self.contentSize)
            window.center()
        } else if !window.isOnActiveSpace {
            window.orderOut(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        model?.handleWindowDidBecomeKey()
    }

    func windowWillClose(_ notification: Notification) {
        model?.cancelTasks()
        model = nil
        tabViewController = nil
        window?.delegate = nil
        window = nil
    }

    // MARK: - Window

    private func makeWindow() -> NSWindow {
        let model = SettingsModel(controller: controller, hotKeys: hotKeys)
        self.model = model

        let tabs = makeTabViewController(model: model)
        tabViewController = tabs

        let window = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.contentSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.isFloatingPanel = false
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.title = L10n.Settings.title()
        window.titlebarAppearsTransparent = false
        window.toolbarStyle = .preference
        window.titlebarSeparatorStyle = .line
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentViewController = tabs
        window.setContentSize(Self.contentSize)
        model.window = window
        return window
    }

    private func makeTabViewController(model: SettingsModel) -> NSTabViewController {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.canPropagateSelectedChildViewControllerTitle = true
        tabs.transitionOptions = []

        let general = NSHostingController(rootView: GeneralSettingsView(model: model))
        general.title = L10n.Settings.generalTab()
        general.sizingOptions = []
        tabs.addTabViewItem(
            makeTabItem(
                viewController: general,
                label: L10n.Settings.generalTab(),
                symbol: "gearshape"
            )
        )

        let subscriptions = NSHostingController(rootView: SubscriptionsSettingsView(model: model))
        subscriptions.title = L10n.Settings.subscriptionsTab()
        subscriptions.sizingOptions = []
        tabs.addTabViewItem(
            makeTabItem(
                viewController: subscriptions,
                label: L10n.Settings.subscriptionsTab(),
                symbol: "link"
            )
        )

        let about = NSHostingController(rootView: AboutSettingsView())
        about.title = L10n.Settings.aboutTab()
        about.sizingOptions = []
        tabs.addTabViewItem(
            makeTabItem(
                viewController: about,
                label: L10n.Settings.aboutTab(),
                symbol: "info.circle"
            )
        )

        return tabs
    }

    private func makeTabItem(
        viewController: NSViewController,
        label: String,
        symbol: String
    ) -> NSTabViewItem {
        let item = NSTabViewItem(viewController: viewController)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        return item
    }
}
