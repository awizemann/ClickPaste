import AppKit
import Carbon.HIToolbox
import ClickPasteCore
import os

/// Inserts text into the app in front: puts it on the general pasteboard, posts Cmd+V, then
/// puts the user's clipboard back.
@MainActor
final class Paster {
    /// How long to wait after the picked menu closes before the keystroke goes out.
    private static let menuCloseDelay: Duration = .milliseconds(50)
    /// How long the target app gets to read the pasteboard before it is restored.
    private static let restoreDelay: Duration = .milliseconds(500)
    /// Marker type that tells clipboard managers to ignore this temporary content
    /// (see nspasteboard.org).
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let logger = Logger(subsystem: "com.clickpaste.app", category: "Paste")
    private let onRefused: @MainActor (PasteDecision.Reason) -> Void

    /// - Parameter onRefused: Called when a paste is refused, with the reason, so the user can be told.
    init(onRefused: @escaping @MainActor (PasteDecision.Reason) -> Void) {
        self.onRefused = onRefused
    }

    /// Pastes `finalText` (the entry's text after any later processing) into `target`.
    /// Exactly one trailing line break is dropped first (`PasteText.prepared`).
    func paste(_ finalText: String, into target: PasteTarget) {
        let text = PasteText.prepared(finalText)
        Task {
            // Let the menu finish closing before the keystroke goes out.
            try? await Task.sleep(for: Self.menuCloseDelay)
            pasteNow(text, into: target)
        }
    }

    private func pasteNow(_ text: String, into target: PasteTarget) {
        let decision = PasteDecision(
            targetApp: target.app?.processIdentifier,
            frontmostApp: NSWorkspace.shared.frontmostApplication?.processIdentifier,
            secureInputEnabled: IsSecureEventInputEnabled(),
            accessibilityGranted: AXIsProcessTrusted()
        )
        if case .refuse(let reason) = decision {
            logger.notice("Not pasting: \(String(describing: reason), privacy: .public)")
            onRefused(reason)
            return
        }

        let pasteboard = NSPasteboard.general
        let saved = Self.snapshot(of: pasteboard)

        pasteboard.declareTypes([.string, Self.transientType], owner: nil)
        pasteboard.setString(text, forType: .string)
        pasteboard.setData(Data(), forType: Self.transientType)
        let ourChangeCount = pasteboard.changeCount

        postCommandV()

        Task {
            try? await Task.sleep(for: Self.restoreDelay)
            guard pasteboard.changeCount == ourChangeCount else {
                logger.notice("Clipboard changed by something else meanwhile; not restoring it")
                return
            }
            Self.restore(saved, to: pasteboard)
        }
    }

    /// Posts Cmd+V down and up with the flags set to Command only, so a still-held Option or
    /// Control key does not leak into the paste.
    private func postCommandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let key = CGKeyCode(kVK_ANSI_V)
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown) else {
                logger.error("Could not create the Cmd+V event")
                return
            }
            event.flags = .maskCommand
            event.post(tap: .cghidEventTap)
        }
    }

    /// Every item on the pasteboard, with every type's data.
    private static func snapshot(of pasteboard: NSPasteboard) -> [[(NSPasteboard.PasteboardType, Data)]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    private static func restore(_ saved: [[(NSPasteboard.PasteboardType, Data)]], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let items = saved.map { pairs in
            let item = NSPasteboardItem()
            for (type, data) in pairs {
                item.setData(data, forType: type)
            }
            return item
        }
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
    }
}
