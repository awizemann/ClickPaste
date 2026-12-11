import AppKit
import ApplicationServices
import Observation
import os

/// Tracks whether ClickPaste is trusted for Accessibility, which both the event tap (swallowing
/// Option + right-click) and posting the synthetic Cmd+V need.
///
/// The status is checked about once a second for the app's lifetime, so windows showing it update
/// on their own when the user switches the permission on (or off) in System Settings. Nothing is
/// asked at launch: the system's prompt and the settings pane open only from `requestAccess()`.
@MainActor
@Observable
final class AccessibilityPermission {
    /// Whether the app is currently trusted for Accessibility.
    private(set) var isGranted = AXIsProcessTrusted()

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var onChange: (@MainActor () -> Void)?
    @ObservationIgnored private let logger = Logger(subsystem: "com.clickpaste.app", category: "Permission")

    /// Starts following the permission. `onChange` is called once straight away and then each
    /// time the permission is granted or taken away.
    func startObserving(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        update()
        onChange()
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                self.update()
            }
        }
    }

    /// Stops following the permission.
    func stopObserving() {
        pollTask?.cancel()
        pollTask = nil
        onChange = nil
    }

    /// Asks for the permission: the system adds ClickPaste to the Accessibility list (and may show
    /// its own prompt), and System Settings opens at Privacy & Security > Accessibility.
    func requestAccess() {
        // `kAXTrustedCheckOptionPrompt` is imported as a mutable global (`extern CFStringRef`), which
        // Swift 6 rejects as not concurrency-safe; its documented value is this string.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openSettings()
    }

    /// Opens System Settings at Privacy & Security > Accessibility.
    func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    private func update() {
        let granted = AXIsProcessTrusted()
        guard granted != isGranted else { return }
        isGranted = granted
        logger.notice("Accessibility permission \(granted ? "granted" : "not granted", privacy: .public)")
        onChange?()
    }
}
