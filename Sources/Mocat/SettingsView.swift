import AppKit
import SwiftUI
import MocatCore

// MARK: - Tab 1: General

@MainActor
struct GeneralSettingsView: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                loginItemRows
            }

            Section {
                shortcutRows
            } header: {
                Text(L10n.Settings.shortcutsSection())
            }

            Section {
                mihomoCoreRows
                tunPermissionRows
            } header: {
                Text(L10n.Settings.coreSection())
            } footer: {
                Text(L10n.Settings.coreFooter())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Login item

    @ViewBuilder
    private var loginItemRows: some View {
        Toggle(
            L10n.Settings.launchAtLogin(),
            isOn: Binding(
                get: { model.isLaunchAtLoginOn },
                set: { model.setLaunchAtLogin($0) }
            )
        )
        .toggleStyle(.switch)
        .disabled(model.isUpdatingLoginItem)

        if model.needsLoginApproval {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .imageScale(.small)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(L10n.Settings.loginApprovalHint())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(L10n.Common.openSystemSettings()) {
                    model.openLoginItemSettings()
                }
                .controlSize(.small)
                .fixedSize()
            }
        }
    }

    // MARK: Global Shortcuts

    @ViewBuilder
    private var shortcutRows: some View {
        HStack(alignment: .center) {
            Text(L10n.Settings.systemProxyShortcut())
            Spacer(minLength: 8)
            ShortcutRecorderView(model: model, action: .systemProxy)
                .frame(
                    width: ShortcutRecorderControl.preferredSize.width,
                    height: ShortcutRecorderControl.preferredSize.height
                )
        }
        HStack(alignment: .center) {
            Text(L10n.Settings.tunShortcut())
            Spacer(minLength: 8)
            ShortcutRecorderView(model: model, action: .tunMode)
                .frame(
                    width: ShortcutRecorderControl.preferredSize.width,
                    height: ShortcutRecorderControl.preferredSize.height
                )
        }
    }

    // MARK: mihomo Core

    @ViewBuilder
    private var mihomoCoreRows: some View {
        LabeledContent(L10n.Settings.mihomoCoreLabel()) {
            HStack(spacing: 6) {
                if model.isCoreBusy {
                    ProgressView()
                        .controlSize(.small)
                    if let progress = model.coreProgressText {
                        Text(progress)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let installation = model.installation {
                    let versionPart = installation.version ?? "installed"
                    let suffix = model.isUpToDate
                        ? L10n.Settings.upToDate()
                        : L10n.Settings.sourceLabel(installation.source)
                    StatusCapsule(text: "\(versionPart) · \(suffix)", tint: .green)

                    if let update = model.availableUpdate, update.hasUpdate {
                        Button(L10n.Settings.updateTo(update.latestVersion)) {
                            model.upgradeMihomo()
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button(L10n.Settings.checkForUpdates()) {
                            model.checkForMihomoUpdate()
                        }
                        .controlSize(.small)
                    }

                    if installation.source != .path {
                        Button(role: .destructive) {
                            model.uninstallMihomo()
                        } label: {
                            Text(L10n.Settings.uninstall())
                                .foregroundStyle(.red)
                        }
                        .controlSize(.small)
                    }
                } else {
                    StatusCapsule(text: L10n.Settings.notInstalled(), tint: .orange)
                    Button(L10n.Settings.autoInstall()) {
                        model.installMihomo()
                    }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: TUN Permission

    @ViewBuilder
    private var tunPermissionRows: some View {
        LabeledContent(L10n.Settings.tunPermissionLabel()) {
            HStack(spacing: 6) {
                if model.isUpdatingTun {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    StatusCapsule(
                        text: model.isTunAuthorized
                            ? L10n.Settings.authorized()
                            : L10n.Settings.notAuthorized(),
                        tint: model.isTunAuthorized ? .green : .orange
                    )
                    if model.isTunAuthorized {
                        Button(role: .destructive) {
                            model.toggleTunAuthorization()
                        } label: {
                            Text(L10n.Settings.revoke())
                                .foregroundStyle(.red)
                        }
                        .controlSize(.small)
                    } else {
                        Button(L10n.Settings.authorize()) {
                            model.toggleTunAuthorization()
                        }
                        .controlSize(.small)
                        .disabled(model.installation == nil)
                    }
                }
            }
        }
    }
}

// MARK: - Tab 2: Subscriptions

@MainActor
struct SubscriptionsSettingsView: View {
    let model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(L10n.Settings.subscriptionsHeader())
                        .font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 4)
                    Text(L10n.Settings.subscriptionsCountHint(model.subscriptions.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                VStack(spacing: 0) {
                    SubscriptionListView(
                        subscriptions: model.subscriptions,
                        activeID: model.activeSubscriptionID,
                        selectedID: model.selectedSubscriptionID,
                        updatingIDs: model.updatingSubscriptionIDs,
                        onSelect: { model.selectSubscriptionRow($0) },
                        onActivate: { model.activateSubscription($0) },
                        onDeleteSelected: { model.removeSelectedSubscription() }
                    )
                    .frame(height: 224)

                    Rectangle()
                        .fill(Color(nsColor: .separatorColor))
                        .frame(height: 0.5)

                    subscriptionActionsRow
                }
                .background(Color(nsColor: .quaternaryLabelColor).opacity(0.28))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
                )
            }

            HStack(spacing: 12) {
                Button(L10n.Settings.editCurrentConfig()) {
                    model.editActiveConfig()
                }
                .controlSize(.small)
                .disabled(model.activeSubscriptionID == nil)

                Button(L10n.Settings.revealProfilesFolder()) {
                    model.revealProfilesFolder()
                }
                .controlSize(.small)

                Spacer()
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .sheet(
            isPresented: Binding(
                get: { model.isShowingAddSheet },
                set: { model.isShowingAddSheet = $0 }
            )
        ) {
            AddSubscriptionSheet(model: model)
        }
    }

    private var subscriptionActionsRow: some View {
        HStack(spacing: 2) {
            Button {
                model.openAddSubscriptionSheet()
            } label: {
                Image(systemName: "plus")
                    .frame(width: 22, height: 20)
            }
            .help(L10n.Settings.addSubscription())

            Button {
                model.removeSelectedSubscription()
            } label: {
                Image(systemName: "minus")
                    .frame(width: 22, height: 20)
            }
            .disabled(model.selectedSubscriptionID == nil)
            .help(L10n.Settings.removeSubscription())

            Spacer(minLength: 8)

            HStack(spacing: 12) {
                Button {
                    model.updateSelectedSubscription()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .imageScale(.small)
                        Text(L10n.Settings.updateSelected())
                    }
                }
                .disabled(
                    model.selectedSubscriptionID == nil
                        || (model.selectedSubscriptionID.map { model.updatingSubscriptionIDs.contains($0) } ?? false)
                )

                Button(L10n.Settings.updateAll()) {
                    model.updateAllSubscriptions()
                }
                .disabled(model.subscriptions.isEmpty || !model.updatingSubscriptionIDs.isEmpty)
            }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: 28)
    }
}

@MainActor
private struct AddSubscriptionSheet: View {
    let model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.Settings.addSubscription())
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.Settings.subscriptionURLLabel())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(
                    "https://example.com/subscribe?token=...",
                    text: Binding(
                        get: { model.addSheetURL },
                        set: { model.addSheetURL = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.Settings.subscriptionNameLabel())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(
                    "My Airport",
                    text: Binding(
                        get: { model.addSheetName },
                        set: { model.addSheetName = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
            }

            if let error = model.addSheetError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if model.isAddingSubscription {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                Button(L10n.Alert.cancel()) {
                    model.isShowingAddSheet = false
                }
                .keyboardShortcut(.cancelAction)
                .disabled(model.isAddingSubscription)

                Button(L10n.Settings.addAndFetch()) {
                    model.addSubscription(name: model.addSheetName, url: model.addSheetURL)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(
                    model.addSheetURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || model.isAddingSubscription
                )
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}

// MARK: - Tab 3: About

@MainActor
struct AboutSettingsView: View {
    var body: some View {
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let buildVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String

        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("Mocat")
                    .font(.title2.weight(.semibold))
                Text("v\(shortVersion)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .help(L10n.Settings.versionTooltip(version: shortVersion, build: buildVersion))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 28)
            .padding(.bottom, 12)

            Form {
                Section {
                    LabeledContent(L10n.Settings.authorLabel()) {
                        ExternalLink(
                            title: "YPJCoding",
                            symbol: "arrow.up.right",
                            destination: SettingsModel.authorProfileURL
                        )
                    }
                    LabeledContent(L10n.Settings.repositoryLabel()) {
                        ExternalLink(
                            title: "GitHub",
                            symbol: "arrow.up.right",
                            destination: SettingsModel.repositoryURL
                        )
                    }
                }
            }
            .formStyle(.grouped)
        }
    }
}

@MainActor
private struct ExternalLink: View {
    let title: String
    let symbol: String?
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            HStack(spacing: 2) {
                Text(title)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .medium))
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Shared Status Capsule (Loupe style)

@MainActor
struct StatusCapsule: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.16)))
            .fixedSize()
    }
}

// MARK: - Shortcut Recorder Bridge

@MainActor
struct ShortcutRecorderView: NSViewRepresentable {
    let model: SettingsModel
    let action: HotKeyActionID

    private var currentBinding: HotKeyBinding? {
        switch action {
        case .systemProxy: model.systemProxyHotKey
        case .tunMode: model.tunHotKey
        }
    }

    func makeNSView(context: Context) -> ShortcutRecorderControl {
        let control = ShortcutRecorderControl()
        control.binding = currentBinding
        control.onCommit = { [model, action] binding in
            model.commitShortcut(binding, for: action)
        }
        control.onClear = { [model, action] in
            model.clearShortcut(for: action)
        }
        return control
    }

    func updateNSView(_ control: ShortcutRecorderControl, context: Context) {
        if !control.isRecording {
            control.binding = currentBinding
        }
    }
}
