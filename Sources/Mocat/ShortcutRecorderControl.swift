import AppKit
import MocatCore

/// Native `24pt` high, `6pt` rounded shortcut recorder matching Loupe's Settings UI.
@MainActor
final class ShortcutRecorderControl: NSControl {
    private enum Metrics {
        static let height: CGFloat = 24
        static let cornerRadius: CGFloat = 6
        static let width: CGFloat = 112
        static let horizontalPadding: CGFloat = 8
        static let clearButtonTrailing: CGFloat = 6
        static let clearButtonSize: CGFloat = 14
        static let labelSpacing: CGFloat = 3
    }

    private static let modifierKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
    static let preferredSize = CGSize(width: Metrics.width, height: Metrics.height)

    var binding: HotKeyBinding? {
        didSet {
            guard binding != oldValue else { return }
            updateDisplay()
        }
    }

    var onCommit: ((HotKeyBinding) -> String?)?
    var onClear: (() -> Void)?
    var onReject: ((String) -> Void)?

    private(set) var isRecording = false

    private let label = NSTextField(labelWithString: "")
    private let clearButton = NSButton()
    private var keyMonitor: Any?
    private var windowObserver: NSObjectProtocol?
    private var hoverTrackingArea: NSTrackingArea?
    private var isHovered = false
    private var labelTrailingToButton: NSLayoutConstraint!
    private var labelTrailingToEdge: NSLayoutConstraint!
    private var isClearButtonVisible = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Metrics.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = false

        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.alignment = .left
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setAccessibilityElement(false)

        clearButton.isBordered = false
        clearButton.imagePosition = .imageOnly
        clearButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: L10n.Settings.clearShortcut()
        )?.withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
        clearButton.contentTintColor = .tertiaryLabelColor
        clearButton.toolTip = L10n.Settings.clearShortcut()
        clearButton.target = self
        clearButton.action = #selector(clearClicked)
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        clearButton.isHidden = true

        addSubview(label)
        addSubview(clearButton)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)

        labelTrailingToButton = label.trailingAnchor.constraint(
            equalTo: clearButton.leadingAnchor,
            constant: -Metrics.labelSpacing
        )
        labelTrailingToEdge = label.trailingAnchor.constraint(
            equalTo: trailingAnchor,
            constant: -Metrics.horizontalPadding
        )
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Metrics.height),
            widthAnchor.constraint(equalToConstant: Metrics.width),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metrics.horizontalPadding),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            labelTrailingToEdge,
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metrics.clearButtonTrailing),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: Metrics.clearButtonSize),
            clearButton.heightAnchor.constraint(equalToConstant: Metrics.clearButtonSize)
        ])

        setAccessibilityRole(.button)
        updateDisplay()
    }

    required init?(coder: NSCoder) { nil }

    isolated deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
    }

    override var acceptsFirstResponder: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            if isRecording {
                layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(dark ? 0.22 : 0.12).cgColor
                layer?.borderWidth = 1.5
                layer?.borderColor = NSColor.systemBlue.cgColor
                layer?.shadowColor = NSColor.systemBlue.cgColor
                layer?.shadowOpacity = dark ? 0.65 : 0.4
                layer?.shadowRadius = 3
                layer?.shadowOffset = .zero
            } else {
                let hoverBoost: CGFloat = isHovered ? 0.04 : 0
                layer?.backgroundColor = (dark ? NSColor.white : NSColor.black)
                    .withAlphaComponent((dark ? 0.08 : 0.05) + hoverBoost).cgColor
                layer?.borderWidth = 0.5
                layer?.borderColor = (dark ? NSColor.white : NSColor.black)
                    .withAlphaComponent(dark ? 0.16 : 0.13).cgColor
                layer?.shadowOpacity = 0
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let windowObserver {
            NotificationCenter.default.removeObserver(windowObserver)
            self.windowObserver = nil
        }
        guard let window else {
            endRecording()
            return
        }
        windowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.endRecording() }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        needsDisplay = true
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        beginRecording()
    }

    override func resignFirstResponder() -> Bool {
        endRecording()
        return super.resignFirstResponder()
    }

    private func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        window?.makeFirstResponder(self)
        installKeyMonitor()
        updateDisplay()
    }

    private func endRecording() {
        guard isRecording else { return }
        isRecording = false
        removeKeyMonitor()
        updateDisplay()
    }

    private struct EventBox: @unchecked Sendable {
        let event: NSEvent
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            let box = EventBox(event: event)
            let result: EventBox? = MainActor.assumeIsolated {
                guard let self, self.isRecording else { return box }
                return self.handleRecordingKeyDown(box.event).map { EventBox(event: $0) }
            }
            return result?.event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handleRecordingKeyDown(_ event: NSEvent) -> NSEvent? {
        if let eventWindow = event.window, eventWindow !== window {
            return event
        }
        let keyCode = event.keyCode
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

        if keyCode == 53 { // Esc
            endRecording()
            return nil
        }
        if (keyCode == 51 || keyCode == 117), flags.isEmpty { // Delete / Forward Delete
            endRecording()
            onClear?()
            return nil
        }
        if Self.modifierKeyCodes.contains(keyCode) {
            return nil
        }

        let candidate = HotKeyBinding(
            keyCode: UInt32(keyCode),
            carbonModifiers: Self.carbonModifiers(from: flags)
        )
        if candidate.invalidReason != nil {
            shake()
            NSSound.beep()
            onReject?(L10n.Settings.shortcutNeedsModifier())
            return nil
        }
        if let errorMessage = onCommit?(candidate) {
            shake()
            NSSound.beep()
            onReject?(errorMessage)
            return nil
        }
        endRecording()
        return nil
    }

    @objc private func clearClicked() {
        endRecording()
        onClear?()
    }

    private func shake() {
        guard let layer else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = [0, -4, 4, -3, 3, -1.5, 0]
        animation.keyTimes = [0, 0.15, 0.35, 0.55, 0.75, 0.9, 1]
        animation.duration = 0.32
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(animation, forKey: "shortcutRecorderShake")
    }

    private func updateDisplay() {
        if isRecording {
            label.stringValue = L10n.Settings.recordingShortcut()
            label.textColor = .labelColor
        } else if let binding {
            label.stringValue = binding.displayName
            label.textColor = .labelColor
        } else {
            label.stringValue = L10n.Settings.noShortcut()
            label.textColor = .tertiaryLabelColor
        }
        let shows = binding != nil && !isRecording
        if shows != isClearButtonVisible {
            isClearButtonVisible = shows
            clearButton.isHidden = !shows
            labelTrailingToButton.isActive = false
            labelTrailingToEdge.isActive = false
            (shows ? labelTrailingToButton : labelTrailingToEdge).isActive = true
        }
        needsDisplay = true
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= HotKeyModifiers.command }
        if flags.contains(.option) { result |= HotKeyModifiers.option }
        if flags.contains(.control) { result |= HotKeyModifiers.control }
        if flags.contains(.shift) { result |= HotKeyModifiers.shift }
        return result
    }
}
