import Carbon.HIToolbox
import Foundation

/// Global shortcuts through Carbon's RegisterEventHotKey: needs no permission and works while other apps are focused.
@MainActor final class Hotkeys {
    static let shared = Hotkeys()
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var installed = false
    static let digitKeyCodes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28] // keys 1...8
    static let toggleID: UInt32 = 100

    func fire(_ id: UInt32) { actions[id]?() }

    /// Replaces every registration; ⌃⌥⌘D hides/shows the bar, ⌃⌥⌘1...8 pick a profile.
    func apply(toggle: Bool, profiles: Bool, onToggle: @escaping () -> Void, onProfile: @escaping (Int) -> Void) {
        install()
        refs.values.forEach { UnregisterEventHotKey($0) }
        refs = [:]; actions = [:]
        let mods = UInt32(controlKey | optionKey | cmdKey)
        if toggle { register(Self.toggleID, UInt32(kVK_ANSI_D), mods); actions[Self.toggleID] = onToggle }
        if profiles {
            for (i, code) in Self.digitKeyCodes.enumerated() {
                register(UInt32(i + 1), code, mods); actions[UInt32(i + 1)] = { onProfile(i) }
            }
        }
    }

    private func register(_ id: UInt32, _ key: UInt32, _ mods: UInt32) {
        var ref: EventHotKeyRef?
        let hk = EventHotKeyID(signature: OSType(0x5744_4B59), id: id)
        if RegisterEventHotKey(key, mods, hk, GetApplicationEventTarget(), 0, &ref) == noErr, let ref { refs[id] = ref }
    }

    private func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async { MainActor.assumeIsolated { Hotkeys.shared.fire(hk.id) } }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
