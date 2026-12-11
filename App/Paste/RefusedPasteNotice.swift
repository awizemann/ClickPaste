import AppKit
import ClickPasteCore

/// A small transient notice near the mouse pointer saying why a paste did not happen.
///
/// It is a borderless, non-activating floating panel with the standard HUD material and system
/// text colours. It never takes focus, stays on the pointer's screen, goes away by itself after a
/// few seconds or when clicked, and only one is shown at a time.
@MainActor
final class RefusedPasteNotice {
    private static let visibleDuration: Duration = .seconds(3)
    /// Distance from the pointer to the notice's top-left corner.
    private static let pointerOffset = NSPoint(x: 14, y: -18)
    private static let margin: CGFloat = 8
    private static let maxTextWidth: CGFloat = 320

    private var panel: NoticePanel?
    private var dismissTask: Task<Void, Never>?
    private var onClick: (() -> Void)?

    /// Shows the sentence for `reason`, replacing any notice already showing.
    /// - Parameter onClick: Called when the user clicks the notice (it closes either way).
    func show(_ reason: PasteDecision.Reason, onClick: (() -> Void)? = nil) {
        dismiss()
        self.onClick = onClick

        let label = NSTextField(wrappingLabelWithString: reason.message)
        label.font = .systemFont(ofSize: NSFont.systemFontSize)
        label.textColor = .labelColor
        label.preferredMaxLayoutWidth = Self.maxTextWidth
        label.isSelectable = false
        label.translatesAutoresizingMaskIntoConstraints = false

        let background = NoticeBackgroundView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.layer?.masksToBounds = true
        background.onClick = { [weak self] in self?.clicked() }
        background.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -12),
            label.topAnchor.constraint(equalTo: background.topAnchor, constant: 8),
            label.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -8),
        ])

        let panel = NoticePanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.setAccessibilityRole(.popover)
        panel.setAccessibilityLabel(reason.message)
        panel.contentView = background

        let size = background.fittingSize
        panel.setFrame(Self.frame(of: size, nearPointer: NSEvent.mouseLocation), display: false)
        panel.orderFrontRegardless()
        NSAccessibility.post(element: panel, notification: .announcementRequested,
                             userInfo: [.announcement: reason.message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        self.panel = panel

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    /// Closes the notice if one is showing.
    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
        panel = nil
        onClick = nil
    }

    private func clicked() {
        let action = onClick
        dismiss()
        action?()
    }

    /// Below and to the right of the pointer, kept inside the visible area of the pointer's screen.
    private static func frame(of size: NSSize, nearPointer pointer: NSPoint) -> NSRect {
        var origin = NSPoint(x: pointer.x + pointerOffset.x, y: pointer.y + pointerOffset.y - size.height)
        let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
        if let visible = screen?.visibleFrame.insetBy(dx: margin, dy: margin) {
            if origin.x + size.width > visible.maxX { origin.x = pointer.x - pointerOffset.x - size.width }
            if origin.y < visible.minY { origin.y = pointer.y - pointerOffset.y }
            origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        }
        return NSRect(origin: origin, size: size)
    }
}

/// The notice's panel: never key, never main, so it cannot take focus from the app in front.
private final class NoticePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The HUD background; a click anywhere on the notice reaches it.
private final class NoticeBackgroundView: NSVisualEffectView {
    var onClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // The label must not swallow the click.
        frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}
