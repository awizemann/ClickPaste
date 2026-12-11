import AppKit
import ApplicationServices
import Observation
import os

/// Tracks whether ClickPaste is trusted for Accessibility, which both the event tap (swallowing
/// Option + right-click) and posting the synthetic Cmd+V need.
@MainActor
@Observable
final class AccessibilityPermission {
    /// Whether the app is currently trusted for Accessibility.
    private(set) var isGranted = AXIsProcessTrusted()

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "com.wizemann.ClickPaste", category: "Permission")

    /// Calls `onGranted` once the permission is granted: immediately if it already is; otherwise
    /// shows the standard system prompt once and checks again about once a second.
    func whenGranted(_ onGranted: @escaping @MainActor () -> Void) {
        if AXIsProcessTrusted() {
            isGranted = true
            onGranted()
            return
        }
        isGranted = false
        logger.notice("Accessibility permission not granted; asking")
        // `kAXTrustedCheckOptionPrompt` is imported as a mutable global (`extern CFStringRef`), which
        // Swift 6 rejects as not concurrency-safe; its documented value is this string.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                if AXIsProcessTrusted() {
                    self.isGranted = true
                    self.logger.notice("Accessibility permission granted")
                    onGranted()
                    return
                }
            }
        }
    }

    /// Stops waiting for the permission.
    func stopWaiting() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Opens System Settings at Privacy & Security > Accessibility.
    func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
