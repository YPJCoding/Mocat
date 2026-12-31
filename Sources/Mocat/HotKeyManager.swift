import AppKit
import Carbon
import MocatCore

enum HotKeyActionID: UInt32, Hashable, CaseIterable, Sendable {
    case systemProxy = 1
    case tunMode = 2
}

/// Registers Mocat's global hot keys (`systemProxy` + `tunMode`) via Carbon `RegisterEventHotKey`
/// (no Accessibility permission required) and re-registers transactionally so failures keep the
/// previous binding intact.
@MainActor
final class HotKeyManager {
    enum RegistrationError: LocalizedError, Equatable {
        case alreadyInUse
        case duplicateBinding
        case carbonFailure(OSStatus)

        var errorDescription: String? {
            switch self {
            case .alreadyInUse:
                L10n.Settings.shortcutAlreadyInUse()
            case .duplicateBinding:
                L10n.Settings.shortcutConflictOther()
            case let .carbonFailure(status):
                L10n.Settings.shortcutRegistrationFailed(status: status)
            }
        }
    }

    private final class CallbackBox {
        weak var manager: HotKeyManager?
        init(manager: HotKeyManager) { self.manager = manager }
    }

    private struct Registration {
        let reference: EventHotKeyRef
        let binding: HotKeyBinding
    }

    nonisolated private static let signature: OSType = 0x4D434154 // MCAT

    private var handler: EventHandlerRef?
    private var callbackBox: Unmanaged<CallbackBox>?
    private var registrations: [HotKeyActionID: Registration] = [:]

    var onPress: ((HotKeyActionID) -> Void)?

    isolated deinit { stop() }

    func activeBinding(for action: HotKeyActionID) -> HotKeyBinding? {
        registrations[action]?.binding
    }

    func apply(_ rawBinding: HotKeyBinding?, for action: HotKeyActionID) throws {
        guard let rawBinding else {
            clear(action)
            return
        }
        let binding = rawBinding.normalized

        if let existing = registrations[action], existing.binding.conflicts(with: binding) {
            return
        }
        for (otherAction, registration) in registrations where otherAction != action {
            if registration.binding.conflicts(with: binding) {
                throw RegistrationError.duplicateBinding
            }
        }

        let installedFreshHandler = (handler == nil)
        do {
            try installHandlerIfNeeded()
            let reference = try register(binding, action: action)
            if let previous = registrations[action] {
                let status = UnregisterEventHotKey(previous.reference)
                guard status == noErr else {
                    UnregisterEventHotKey(reference)
                    throw RegistrationError.carbonFailure(status)
                }
            }
            registrations[action] = Registration(reference: reference, binding: binding)
        } catch {
            if installedFreshHandler, registrations.isEmpty {
                removeHandler()
            }
            throw error
        }
    }

    func clear(_ action: HotKeyActionID) {
        if let registration = registrations.removeValue(forKey: action) {
            UnregisterEventHotKey(registration.reference)
        }
        if registrations.isEmpty {
            removeHandler()
        }
    }

    func stop() {
        for registration in registrations.values {
            UnregisterEventHotKey(registration.reference)
        }
        registrations.removeAll()
        removeHandler()
    }

    // MARK: - Carbon plumbing

    private func installHandlerIfNeeded() throws {
        guard handler == nil else { return }
        let retainedBox = Unmanaged.passRetained(CallbackBox(manager: self))
        var type = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var installedHandler: EventHandlerRef?
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(
                event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &identifier
            )
            guard status == noErr, identifier.signature == HotKeyManager.signature else {
                return OSStatus(eventNotHandledErr)
            }
            let id = identifier.id
            return MainActor.assumeIsolated {
                let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
                guard let manager = box.manager,
                      let action = HotKeyActionID(rawValue: id),
                      manager.registrations[action] != nil else {
                    return OSStatus(eventNotHandledErr)
                }
                manager.onPress?(action)
                return noErr
            }
        }, 1, &type, retainedBox.toOpaque(), &installedHandler)

        guard status == noErr, let installedHandler else {
            retainedBox.release()
            throw RegistrationError.carbonFailure(status == noErr ? OSStatus(eventInternalErr) : status)
        }
        callbackBox = retainedBox
        handler = installedHandler
    }

    private func removeHandler() {
        guard let handler else {
            callbackBox?.release()
            callbackBox = nil
            return
        }
        guard RemoveEventHandler(handler) == noErr else { return }
        self.handler = nil
        callbackBox?.release()
        callbackBox = nil
    }

    private func register(_ binding: HotKeyBinding, action: HotKeyActionID) throws -> EventHotKeyRef {
        let identifier = EventHotKeyID(signature: Self.signature, id: action.rawValue)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode, binding.carbonModifiers, identifier, GetApplicationEventTarget(), 0, &reference
        )
        guard status == noErr, let reference else {
            if status == eventHotKeyExistsErr {
                throw RegistrationError.alreadyInUse
            }
            throw RegistrationError.carbonFailure(status == noErr ? OSStatus(eventInternalErr) : status)
        }
        return reference
    }
}
