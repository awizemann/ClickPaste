import Foundation

/// The modifier keys of a keyboard shortcut, as plain values (no Carbon or AppKit flags; the app
/// converts them).
public struct HotKeyModifiers: OptionSet, Sendable, Hashable, Codable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let control = HotKeyModifiers(rawValue: 1 << 0)
    public static let option = HotKeyModifiers(rawValue: 1 << 1)
    public static let shift = HotKeyModifiers(rawValue: 1 << 2)
    public static let command = HotKeyModifiers(rawValue: 1 << 3)

    /// Every modifier this type knows about.
    public static let all: HotKeyModifiers = [.control, .option, .shift, .command]

    /// The modifiers as symbols in the standard macOS order: ⌃ ⌥ ⇧ ⌘ (for example "⌃⌥").
    public var symbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

/// A global keyboard shortcut: a virtual key code (as used by macOS keyboard events) plus
/// modifier keys.
public struct HotKey: Sendable, Hashable, Codable {
    /// The virtual key code of the key, for example 9 for the V key on an ANSI keyboard.
    public var keyCode: UInt16
    public var modifiers: HotKeyModifiers

    public init(keyCode: UInt16, modifiers: HotKeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Virtual key code of the V key (`kVK_ANSI_V`).
    static let keyCodeV: UInt16 = 9

    /// The shortcut ClickPaste starts with: Control + Option + V.
    public static let `default` = HotKey(keyCode: keyCodeV, modifiers: [.control, .option])

    // MARK: Validation

    /// Why a key combination cannot be used as the shortcut.
    public enum Problem: Sendable, Hashable {
        /// None of Control, Option or Command is held (Shift alone or no modifier at all).
        case needsModifier
        /// The key is itself a modifier key (Shift, Control, Option, Command, Caps Lock, Fn).
        case modifierKeyOnly
        /// The key code is outside the range of keys on a Mac keyboard.
        case unsupportedKey

        /// One short sentence for the settings window.
        public var message: String {
            switch self {
            case .needsModifier: "Include Control, Option or Command."
            case .modifierKeyOnly: "Add a key to the modifiers."
            case .unsupportedKey: "That key cannot be used."
            }
        }
    }

    /// Virtual key codes of the modifier keys themselves: right Command (54), Command (55),
    /// Shift (56), Caps Lock (57), Option (58), Control (59), right Shift (60), right Option (61),
    /// right Control (62) and Fn (63).
    static let modifierKeyCodes: ClosedRange<UInt16> = 54...63

    /// The highest virtual key code a Mac keyboard produces.
    static let highestKeyCode: UInt16 = 0x7F

    /// What is wrong with this combination as a shortcut, or `nil` if it can be used.
    ///
    /// The key is checked first (a bare modifier key or an unknown key code is never usable), then
    /// the modifiers: at least one of Control, Option or Command must be held.
    public var problem: Problem? {
        if keyCode > Self.highestKeyCode { return .unsupportedKey }
        if Self.modifierKeyCodes.contains(keyCode) { return .modifierKeyOnly }
        if modifiers.isDisjoint(with: [.control, .option, .command]) { return .needsModifier }
        return nil
    }

    /// Whether this combination can be used as the shortcut.
    public var isValid: Bool { problem == nil }

    // MARK: Display

    /// The shortcut as shown to the user: the modifier symbols followed by `keyName`
    /// (for example "⌃⌥V" for the name "V").
    public func displayString(keyName: String) -> String {
        modifiers.symbols + keyName
    }

    // MARK: Property list form

    private static let keyCodeKey = "keyCode"
    private static let modifiersKey = "modifiers"

    /// A plain property-list form for storing in UserDefaults: `["keyCode": Int, "modifiers": Int]`.
    public var propertyList: [String: Int] {
        [Self.keyCodeKey: Int(keyCode), Self.modifiersKey: Int(modifiers.rawValue)]
    }

    /// Reads a shortcut back from its property-list form, defensively: anything missing,
    /// malformed, out of range or not a valid shortcut gives the default.
    public init(propertyList: Any?) {
        guard let dictionary = propertyList as? [String: Any],
              let keyCode = Self.integer(dictionary[Self.keyCodeKey]),
              let rawModifiers = Self.integer(dictionary[Self.modifiersKey]),
              (0...Int(Self.highestKeyCode)).contains(keyCode),
              (0...Int(HotKeyModifiers.all.rawValue)).contains(rawModifiers)
        else {
            self = .default
            return
        }
        let modifiers = HotKeyModifiers(rawValue: UInt8(rawModifiers))
        // Unknown bits mean the value was not written by this type.
        guard modifiers.isSubset(of: .all) else {
            self = .default
            return
        }
        let candidate = HotKey(keyCode: UInt16(keyCode), modifiers: modifiers)
        self = candidate.isValid ? candidate : .default
    }

    /// A whole number from a property-list value. Booleans and fractional numbers are rejected,
    /// even though Foundation bridges both to `NSNumber`.
    private static func integer(_ value: Any?) -> Int? {
        // `is Bool` / `as? Int` are too permissive on bridged numbers (an `NSNumber` of 1 passes
        // as `true`), so the CoreFoundation type decides what is a Boolean.
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID()
        else { return nil }
        return Int(exactly: number)
    }
}
