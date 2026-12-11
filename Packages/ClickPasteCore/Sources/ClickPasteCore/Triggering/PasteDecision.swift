/// Whether the text picked from the pointer menu may be pasted now.
public enum PasteDecision: Sendable, Hashable {
    /// Safe to paste into the app that was in front when the menu opened.
    case paste
    /// Do not paste; leave the clipboard untouched.
    case refuse(Reason)

    /// Why a paste was refused.
    public enum Reason: Sendable, Hashable {
        /// The Accessibility permission is not granted, so the paste keystroke would be dropped.
        case accessibilityNotGranted
        /// No app was in front when the menu opened, so there is nowhere known to paste.
        case noTargetApp
        /// A different app is in front now than when the menu opened.
        case frontmostAppChanged
        /// Secure keyboard entry is on (a password field or a terminal setting), which blocks
        /// synthetic keystrokes and means the user is typing something sensitive.
        case secureInputEnabled
    }

    /// Decides whether to paste.
    /// - Parameters:
    ///   - targetApp: Identifier (for example the process identifier) of the app that was
    ///     frontmost when the menu opened, or `nil` if there was none.
    ///   - frontmostApp: Identifier of the app that is frontmost now, or `nil` if there is none.
    ///   - secureInputEnabled: Whether secure keyboard entry is currently on.
    ///   - accessibilityGranted: Whether this app may post keystrokes (the Accessibility permission).
    public init<ID: Equatable>(targetApp: ID?, frontmostApp: ID?, secureInputEnabled: Bool, accessibilityGranted: Bool) {
        guard accessibilityGranted else {
            self = .refuse(.accessibilityNotGranted)
            return
        }
        guard let targetApp else {
            self = .refuse(.noTargetApp)
            return
        }
        guard frontmostApp == targetApp else {
            self = .refuse(.frontmostAppChanged)
            return
        }
        if secureInputEnabled {
            self = .refuse(.secureInputEnabled)
            return
        }
        self = .paste
    }
}
