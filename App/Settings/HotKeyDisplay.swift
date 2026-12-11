import AppKit
import Carbon.HIToolbox
import ClickPasteCore

extension HotKey {
    /// The shortcut as shown to the user, for example "⌃⌥V", with the key named as on the
    /// current keyboard layout.
    var displayString: String {
        displayString(keyName: KeyNames.name(for: keyCode))
    }

    /// The key and modifiers of a key-down event (it may not be a valid shortcut; see `problem`).
    init(event: NSEvent) {
        self.init(keyCode: event.keyCode, modifiers: HotKeyModifiers(event.modifierFlags))
    }
}

extension HotKeyModifiers {
    /// The shortcut modifiers among AppKit's modifier flags (Caps Lock, Fn and the like are ignored).
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.command) { insert(.command) }
    }
}

/// Names for virtual key codes, as printed on the keys.
enum KeyNames {
    /// Keys that do not type a character, named by their usual symbol or word.
    private static let special: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Help: "Help", kVK_ANSI_KeypadEnter: "⌤", kVK_ANSI_KeypadClear: "⌧",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
        kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    /// The key's name: a symbol or word for special keys, else the character it types on the
    /// current keyboard layout (upper-cased), else its key code.
    static func name(for keyCode: UInt16) -> String {
        if let name = special[Int(keyCode)] { return name }
        if let character = character(for: keyCode) {
            return character.uppercased()
        }
        return "Key \(keyCode)"
    }

    /// The character the key types with no modifiers on the current keyboard layout.
    private static func character(for keyCode: UInt16) -> String? {
        let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
            ?? TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
        guard let source,
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layoutData = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layoutData.withUnsafeBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                base.assumingMemoryBound(to: UCKeyboardLayout.self),
                keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState,
                characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let string = String(utf16CodeUnits: characters, count: length)
        // Control characters (for keys like Clear) are not worth showing.
        guard !string.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }),
              !string.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return string
    }
}
