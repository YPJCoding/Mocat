import AppKit
import SwiftUI
import MocatCore

/// Borderless native `NSTableView` bridge for the subscription list (matching Loupe's
/// `ScanDirectoryListView` style).
@MainActor
struct SubscriptionListView: NSViewRepresentable {
    let subscriptions: [SubscriptionProfile]
    let activeID: UUID?
    let selectedID: UUID?
    let updatingIDs: Set<UUID>
    let onSelect: (UUID?) -> Void
    let onActivate: (UUID) -> Void
    let onDeleteSelected: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> SubscriptionListContainerView {
        let container = SubscriptionListContainerView()
        let tableView = container.tableView
        let coordinator = context.coordinator
        coordinator.attach(container)

        tableView.dataSource = coordinator
        tableView.delegate = coordinator
        tableView.target = coordinator
        tableView.doubleAction = #selector(Coordinator.tableViewDoubleClicked(_:))
        tableView.onDeleteSelected = { [weak coordinator] in coordinator?.deleteSelected() }

        coordinator.reload(force: true)
        container.updateEmptyState(isEmpty: subscriptions.isEmpty)
        return container
    }

    func updateNSView(_ container: SubscriptionListContainerView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        container.tableView.onDeleteSelected = { [weak coordinator] in coordinator?.deleteSelected() }
        container.updateEmptyState(isEmpty: subscriptions.isEmpty)
        coordinator.reloadIfNeeded()
        coordinator.synchronizeSelection()
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: SubscriptionListView
        private weak var container: SubscriptionListContainerView?
        private var lastSubscriptions: [SubscriptionProfile]?
        private var lastActiveID: UUID?
        private var lastUpdatingIDs: Set<UUID>?

        init(parent: SubscriptionListView) { self.parent = parent }

        private var tableView: SubscriptionTableView? { container?.tableView }

        func attach(_ container: SubscriptionListContainerView) { self.container = container }

        func numberOfRows(in tableView: NSTableView) -> Int {
            parent.subscriptions.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let profile = parent.subscriptions[row]
            let cellView: SubscriptionCellView
            if let existing = tableView.makeView(withIdentifier: SubscriptionCellView.identifier, owner: self) as? SubscriptionCellView {
                cellView = existing
            } else {
                cellView = SubscriptionCellView()
            }

            let isActive = (profile.id == parent.activeID)
            let isUpdating = parent.updatingIDs.contains(profile.id)

            cellView.configure(
                profile: profile,
                isActive: isActive,
                isUpdating: isUpdating
            )
            return cellView
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard let tableView = notification.object as? NSTableView else { return }
            let row = tableView.selectedRow
            let id = (row >= 0 && row < parent.subscriptions.count) ? parent.subscriptions[row].id : nil
            parent.onSelect(id)
        }

        @objc func tableViewDoubleClicked(_ sender: NSTableView) {
            let row = sender.clickedRow
            guard row >= 0, row < parent.subscriptions.count else { return }
            parent.onActivate(parent.subscriptions[row].id)
        }

        func deleteSelected() {
            guard let tableView, tableView.selectedRow >= 0 else { return }
            parent.onDeleteSelected()
        }

        func reloadIfNeeded() {
            guard parent.subscriptions != lastSubscriptions
                    || parent.activeID != lastActiveID
                    || parent.updatingIDs != lastUpdatingIDs else {
                return
            }
            reload()
        }

        func reload(force: Bool = false) {
            guard let tableView else { return }
            lastSubscriptions = parent.subscriptions
            lastActiveID = parent.activeID
            lastUpdatingIDs = parent.updatingIDs
            tableView.reloadData()
            synchronizeSelection()
        }

        func synchronizeSelection() {
            guard let tableView else { return }
            let desiredRow = parent.selectedID.flatMap { id in
                parent.subscriptions.firstIndex(where: { $0.id == id })
            } ?? -1
            if tableView.selectedRow != desiredRow {
                if desiredRow >= 0 {
                    tableView.selectRowIndexes(IndexSet(integer: desiredRow), byExtendingSelection: false)
                } else {
                    tableView.deselectAll(nil)
                }
            }
        }
    }
}

// MARK: - Container

@MainActor
final class SubscriptionListContainerView: NSView {
    let tableView: SubscriptionTableView
    private let scrollView: NSScrollView
    private let emptyLabel: NSTextField

    override init(frame frameRect: NSRect) {
        let scrollView = NSScrollView()
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false

        let tableView = SubscriptionTableView()
        tableView.headerView = nil
        tableView.style = .plain
        tableView.rowHeight = 28
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.backgroundColor = .clear
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.selectionHighlightStyle = .regular
        tableView.allowsMultipleSelection = false
        tableView.allowsEmptySelection = true

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("SubscriptionColumn"))
        column.isEditable = false
        column.minWidth = 100
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)

        scrollView.documentView = tableView

        let emptyLabel = NSTextField(labelWithString: L10n.Settings.emptySubscriptionsHint())
        emptyLabel.font = .systemFont(ofSize: 12)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center

        self.scrollView = scrollView
        self.tableView = tableView
        self.emptyLabel = emptyLabel
        super.init(frame: frameRect)

        addSubview(scrollView)
        addSubview(emptyLabel)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateEmptyState(isEmpty: Bool) {
        emptyLabel.stringValue = L10n.Settings.emptySubscriptionsHint()
        emptyLabel.isHidden = !isEmpty
    }
}

@MainActor
final class SubscriptionTableView: NSTableView {
    var onDeleteSelected: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let isDeleteKey = event.keyCode == 51 || event.keyCode == 117
        let hasNoModifier = event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
        if isDeleteKey, hasNoModifier, selectedRow >= 0 {
            onDeleteSelected?()
            return
        }
        super.keyDown(with: event)
    }
}

// MARK: - Cell View

@MainActor
final class SubscriptionCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("SubscriptionCell")

    private let dotView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let trailingLabel = NSTextField(labelWithString: "")
    private var isActiveRow = false
    private var hasErrorRow = false

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let fmt = RelativeDateTimeFormatter()
        fmt.unitsStyle = .short
        return fmt
    }()

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { updateColors(emphasized: backgroundStyle == .emphasized) }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        identifier = Self.identifier

        dotView.imageScaling = .scaleProportionallyUpOrDown

        nameLabel.font = .systemFont(ofSize: 13)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.maximumNumberOfLines = 1

        trailingLabel.font = .systemFont(ofSize: 11)
        trailingLabel.alignment = .right
        trailingLabel.lineBreakMode = .byTruncatingTail
        trailingLabel.maximumNumberOfLines = 1

        addSubview(dotView)
        addSubview(nameLabel)
        addSubview(trailingLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(profile: SubscriptionProfile, isActive: Bool, isUpdating: Bool) {
        isActiveRow = isActive
        hasErrorRow = (profile.lastError != nil && !isUpdating)

        let symbolName = isActive ? "checkmark.circle.fill" : "circle"
        dotView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .medium))

        nameLabel.stringValue = profile.name

        if isUpdating {
            trailingLabel.stringValue = L10n.Settings.updatingBadge()
            toolTip = profile.url
        } else if let error = profile.lastError {
            trailingLabel.stringValue = L10n.Settings.failedBadge()
            toolTip = error
        } else if let date = profile.lastUpdatedAt {
            if abs(Date().timeIntervalSince(date)) < 15 {
                trailingLabel.stringValue = L10n.Settings.justNow()
            } else {
                trailingLabel.stringValue = Self.relativeFormatter.localizedString(for: date, relativeTo: Date())
            }
            toolTip = profile.url
        } else {
            trailingLabel.stringValue = ""
            toolTip = profile.url
        }

        updateColors(emphasized: backgroundStyle == .emphasized)
        needsLayout = true
    }

    private func updateColors(emphasized: Bool) {
        if emphasized {
            nameLabel.textColor = .alternateSelectedControlTextColor
            trailingLabel.textColor = NSColor.alternateSelectedControlTextColor.withAlphaComponent(0.85)
            dotView.contentTintColor = .alternateSelectedControlTextColor
        } else {
            nameLabel.textColor = .labelColor
            trailingLabel.textColor = hasErrorRow ? .systemOrange : .secondaryLabelColor
            dotView.contentTintColor = isActiveRow ? .systemGreen : .tertiaryLabelColor
        }
    }

    override func layout() {
        super.layout()
        let iconSize: CGFloat = 14
        let leftPad: CGFloat = 10
        let rightPad: CGFloat = 10

        dotView.frame = NSRect(
            x: leftPad,
            y: (bounds.height - iconSize) / 2,
            width: iconSize,
            height: iconSize
        )

        let trailingWidth = min(96, ceil(trailingLabel.intrinsicContentSize.width) + 4)
        let trailingX = bounds.width - rightPad - trailingWidth
        trailingLabel.frame = NSRect(
            x: trailingX,
            y: (bounds.height - 15) / 2,
            width: trailingWidth,
            height: 15
        )

        let textX = leftPad + iconSize + 8
        let nameWidth = max(0, trailingX - textX - 8)
        nameLabel.frame = NSRect(
            x: textX,
            y: (bounds.height - 17) / 2,
            width: nameWidth,
            height: 17
        )
    }
}
