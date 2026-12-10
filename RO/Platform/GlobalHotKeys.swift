import Carbon.HIToolbox
import ROCore

/// System-wide hot keys (RO's commodity hotkeys) with Carbon's `RegisterEventHotKey`,
/// which needs no Accessibility permission. Registering replaces the previous set.
@MainActor
final class GlobalHotKeys {
    static let shared = GlobalHotKeys()

    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: ButtonAction] = [:]
    private var handler: EventHandlerRef?
    private var pressed: (@MainActor (ButtonAction) -> Void)?
    /// 'RO  ' – tells our hot keys from others in the event.
    nonisolated private static let signature: OSType = 0x524F_2020

    /// Registers `keys` and drops the ones registered before. Returns the keys that
    /// could not be registered (another app has the combination).
    func register(_ keys: [GlobalHotKey], pressed: @escaping @MainActor (ButtonAction) -> Void) -> [String] {
        unregisterAll()
        self.pressed = pressed
        guard !keys.isEmpty else { return [] }
        installHandler()
        var failed: [String] = []
        for (i, key) in keys.enumerated() {
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(i + 1))
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(key.keyCode, key.modifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                actions[id.id] = key.action
            } else {
                failed.append(key.display)
            }
        }
        return failed
    }

    private func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        actions = [:]
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == GlobalHotKeys.signature else { return OSStatus(eventNotHandledErr) }
            // Carbon delivers application events on the main thread.
            MainActor.assumeIsolated { GlobalHotKeys.shared.fire(id.id) }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    private func fire(_ id: UInt32) {
        guard let action = actions[id] else { return }
        // After the event handler returns, so the action may open windows and requesters.
        DispatchQueue.main.async { [pressed] in pressed?(action) }
    }

    /// The current keyboard layout, character → key code, so `ctrl+opt+z` means the key
    /// labelled Z on a German keyboard too.
    static func currentLayout() -> [Character: UInt32] {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var map: [Character: UInt32] = [:]
        data.withUnsafeBytes { raw in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            for code in UInt16(0)..<128 {
                var dead: UInt32 = 0
                var chars = [UniChar](repeating: 0, count: 4)
                var length = 0
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &length, &chars)
                guard status == noErr, length == 1,
                      let c = String(utf16CodeUnits: chars, count: length).lowercased().first,
                      map[c] == nil else { continue }
                map[c] = UInt32(code)
            }
        }
        return map
    }
}
