import AppKit
import ClickPasteCore

/// Shows the fill-in panel for an entry with blanks: one field per blank and a live preview of
/// the text that will be inserted. One panel at a time.
@MainActor
final class FillInController: NSObject, NSTextFieldDelegate {
    private static let panelWidth: CGFloat = 440
    private static let margin: CGFloat = 20
    private static let previewMaxHeight: CGFloat = 180
    private static let previewInset = NSSize(width: 8, height: 8)
    private static let previewFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    /// The design's amber for blanks (#8A4B00 on #FCEBD3), with a dark mode equivalent.
    private static let amberText = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0xF6 / 255, green: 0xC6 / 255, blue: 0x8B / 255, alpha: 1)
            : NSColor(srgbRed: 0x8A / 255, green: 0x4B / 255, blue: 0x00 / 255, alpha: 1)
    }
    private static let amberBackground = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0x4D / 255, green: 0x32 / 255, blue: 0x16 / 255, alpha: 1)
            : NSColor(srgbRed: 0xFC / 255, green: 0xEB / 255, blue: 0xD3 / 255, alpha: 1)
    }

    /// What is on screen while the panel is open.
    private struct Session {
        let panel: FillInPanel
        let template: BlankTemplate
        let blanks: [Blank]
        let fields: [NSTextField]
        let preview: NSTextView
        let previewHeight: NSLayoutConstraint
        let onInsert: (String) -> Void
    }

    private let lastValues: BlankValuesStore
    private var session: Session?

    init(lastValues: BlankValuesStore = BlankValuesStore()) {
        self.lastValues = lastValues
    }

    /// Shows the panel near the pointer for `entry`, whose text must contain blanks.
    /// - Parameter onInsert: Called with the final text after the user chose Insert and the panel
    ///   has closed. Not called on cancel.
    func show(_ entry: Entry, onInsert: @escaping (String) -> Void) {
        cancel()
        let template = BlankTemplate(entry.body)
        let blanks = template.blanks
        guard !blanks.isEmpty else { return }

        let panel = FillInPanel(contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: 200))
        panel.onCancel = { [weak self] in self?.cancel() }

        // Fields, pre-filled with the last value used for that name, else the default.
        let fields = blanks.map { blank in
            let field = NSTextField(string: lastValues.lastValue(for: blank.name) ?? blank.defaultValue)
            field.placeholderString = blank.defaultValue.isEmpty ? nil : blank.defaultValue
            field.delegate = self
            field.setAccessibilityLabel(blank.name)
            return field
        }
        for (index, field) in fields.enumerated() {
            field.nextKeyView = fields[(index + 1) % fields.count]
        }

        let (previewBox, preview, previewHeight) = makePreview()
        let content = makeContent(title: entry.title, folder: Self.folderName(of: entry),
                                  blanks: blanks, fields: fields, previewBox: previewBox)
        panel.contentView = content
        panel.autorecalculatesKeyViewLoop = false
        panel.initialFirstResponder = fields.first

        session = Session(panel: panel, template: template, blanks: blanks, fields: fields,
                          preview: preview, previewHeight: previewHeight, onInsert: onInsert)
        updatePreview()

        let size = content.fittingSize
        let mouse = NSEvent.mouseLocation
        let frame = panel.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        panel.setFrame(Self.onScreen(NSRect(x: mouse.x + 8, y: mouse.y - 8 - frame.height,
                                            width: frame.width, height: frame.height), near: mouse),
                       display: false)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(fields.first)
    }

    /// Closes the panel without inserting anything. Does nothing if no panel is open.
    func cancel() {
        guard let session else { return }
        self.session = nil
        session.panel.orderOut(nil)
    }

    // MARK: Actions

    @objc private func insertClicked(_ sender: Any?) {
        guard let session else { return }
        let values = currentValues()
        lastValues.remember(values, for: session.blanks.map(\.name))
        let text = session.template.rendered(with: values)
        self.session = nil
        session.panel.orderOut(nil)
        session.onInsert(text)
    }

    @objc private func cancelClicked(_ sender: Any?) {
        cancel()
    }

    func controlTextDidChange(_ notification: Notification) {
        updatePreview()
    }

    /// Typed values by blank name. An empty field is left out, so its default (if any) is used.
    private func currentValues() -> [String: String] {
        guard let session else { return [:] }
        var values: [String: String] = [:]
        for (blank, field) in zip(session.blanks, session.fields) where !field.stringValue.isEmpty {
            values[blank.name] = field.stringValue
        }
        return values
    }

    // MARK: Preview

    /// Redraws the preview: the final text with each blank's value highlighted, or the blank's
    /// name as a placeholder when it would insert nothing.
    private func updatePreview() {
        guard let session else { return }
        let values = currentValues()
        let defaults = Dictionary(session.blanks.map { ($0.name, $0.defaultValue) }) { first, _ in first }
        let plain: [NSAttributedString.Key: Any] = [.font: Self.previewFont, .foregroundColor: NSColor.labelColor]
        let highlighted: [NSAttributedString.Key: Any] = [
            .font: Self.previewFont, .foregroundColor: Self.amberText, .backgroundColor: Self.amberBackground,
        ]

        let text = NSMutableAttributedString()
        for segment in session.template.segments {
            switch segment {
            case .text(let range):
                text.append(NSAttributedString(string: String(session.template.source[range]), attributes: plain))
            case .blank(let occurrence):
                let value = values[occurrence.name] ?? defaults[occurrence.name] ?? ""
                let shown = value.isEmpty ? occurrence.name : value
                text.append(NSAttributedString(string: shown, attributes: highlighted))
            }
        }
        session.preview.textStorage?.setAttributedString(text)
        session.preview.setAccessibilityValue(session.template.rendered(with: values))

        // Grow with the text up to a cap; beyond it the preview scrolls.
        let textWidth = Self.panelWidth - 2 * Self.margin - 2 * Self.previewInset.width - 12
        let used = text.boundingRect(with: NSSize(width: textWidth, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        let lineHeight = ceil(Self.previewFont.ascender - Self.previewFont.descender + Self.previewFont.leading)
        let height = min(Self.previewMaxHeight, max(ceil(used), lineHeight) + 2 * Self.previewInset.height + 2)
        guard height != session.previewHeight.constant else { return }
        session.previewHeight.constant = height
        resizeKeepingTop(session.panel)
    }

    private func resizeKeepingTop(_ panel: NSPanel) {
        guard panel.isVisible, let content = panel.contentView else { return }
        let old = panel.frame
        let size = panel.frameRect(forContentRect: NSRect(origin: .zero, size: content.fittingSize)).size
        let frame = NSRect(x: old.minX, y: old.maxY - size.height, width: size.width, height: size.height)
        panel.setFrame(Self.onScreen(frame, near: NSPoint(x: old.midX, y: old.maxY)), display: true)
    }

    // MARK: Layout

    private func makePreview() -> (NSView, NSTextView, NSLayoutConstraint) {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.autohidesScrollers = true
        let textView = (scroll.documentView as? NSTextView) ?? NSTextView()
        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.textContainerInset = Self.previewInset
        textView.setAccessibilityLabel("This will be inserted")

        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = 8
        box.borderColor = .separatorColor
        box.fillColor = .textBackgroundColor
        box.contentViewMargins = .zero
        box.contentView = scroll

        let height = box.heightAnchor.constraint(equalToConstant: 40)
        height.isActive = true
        return (box, textView, height)
    }

    private func makeContent(title: String, folder: String?, blanks: [Blank], fields: [NSTextField],
                             previewBox: NSView) -> NSView {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let folderLabel = NSTextField(labelWithString: folder ?? "")
        folderLabel.font = .systemFont(ofSize: 11)
        folderLabel.textColor = .secondaryLabelColor
        let header = NSStackView(views: [titleLabel, NSView(), folderLabel])
        header.alignment = .firstBaseline

        let caption = NSTextField(labelWithString: "This will be inserted")
        caption.font = .systemFont(ofSize: 11, weight: .semibold)
        caption.textColor = .secondaryLabelColor
        let previewGroup = NSStackView(views: [caption, previewBox])
        previewGroup.orientation = .vertical
        previewGroup.alignment = .leading
        previewGroup.spacing = 6
        previewBox.widthAnchor.constraint(equalTo: previewGroup.widthAnchor).isActive = true

        let rows = zip(blanks, fields).map { blank, field -> [NSView] in
            let label = NSTextField(labelWithString: blank.name)
            label.lineBreakMode = .byTruncatingTail
            return [label, field]
        }
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 10
        grid.columnSpacing = 12
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        // Long blank names truncate instead of squeezing the fields.
        for row in rows {
            row[0].widthAnchor.constraint(lessThanOrEqualToConstant: 140).isActive = true
        }

        let hint = NSTextField(labelWithString: "Return inserts. Esc cancels.")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelClicked(_:)))
        cancel.keyEquivalent = "\u{1b}"
        let insert = NSButton(title: "Insert", target: self, action: #selector(insertClicked(_:)))
        insert.keyEquivalent = "\r"
        let footer = NSStackView(views: [hint, NSView(), cancel, insert])
        footer.alignment = .centerY
        footer.spacing = 10

        let stack = NSStackView(views: [header, previewGroup, grid, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 18, left: Self.margin, bottom: 18, right: Self.margin)
        stack.translatesAutoresizingMaskIntoConstraints = false
        for view in [header, previewGroup, grid, footer] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * Self.margin).isActive = true
        }

        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: Self.panelWidth),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])
        return content
    }

    /// The name of the folder holding `entry`, or `nil` for an entry at the library root.
    private static func folderName(of entry: Entry) -> String? {
        let parts = entry.relativePath.split(separator: "/")
        return parts.count > 1 ? String(parts[parts.count - 2]) : nil
    }

    /// `frame` moved (not resized) to lie fully within the visible area of the screen holding
    /// `point`.
    private static func onScreen(_ frame: NSRect, near point: NSPoint) -> NSRect {
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame.insetBy(dx: 8, dy: 8) else { return frame }
        var result = frame
        result.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        result.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        return result
    }
}
