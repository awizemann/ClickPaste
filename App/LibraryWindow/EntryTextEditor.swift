import AppKit
import ClickPasteCore
import SwiftUI

/// The "Text to insert" editor: a plain-text `NSTextView` in a monospaced font with every blank
/// highlighted in amber as you type.
///
/// Plain text only: no rich text, no smart quotes or dashes, no text replacement, spelling
/// correction or other substitutions, since any of them would silently change commands. The
/// typed text goes to the editor model on every change; the view is only reloaded from the model
/// when ``LibraryEditor/draftRevision`` changes (another entry, or the file changed on disk), so
/// saving never moves the cursor or clears undo.
struct EntryTextEditor: NSViewRepresentable {
    let editor: LibraryEditor

    func makeCoordinator() -> Coordinator { Coordinator(editor: editor) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        let textView = (scroll.documentView as? NSTextView) ?? NSTextView()
        Self.configure(textView)
        textView.delegate = context.coordinator
        context.coordinator.textView = textView
        context.coordinator.load(editor.draftText, revision: editor.draftRevision)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.editor = editor
        if coordinator.revision != editor.draftRevision {
            coordinator.load(editor.draftText, revision: editor.draftRevision)
        }
    }

    private static func configure(_ textView: NSTextView) {
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsImageEditing = false
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.enabledTextCheckingTypes = 0
        textView.inlinePredictionType = .no
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 8, height: 10)
        textView.font = Coordinator.font
        textView.typingAttributes = Coordinator.plainAttributes
        textView.setAccessibilityLabel("Text to insert")
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        static var plainAttributes: [NSAttributedString.Key: Any] {
            [.font: font, .foregroundColor: NSColor.textColor]
        }

        var editor: LibraryEditor
        weak var textView: NSTextView?
        /// The editor model's draft revision the text view last loaded.
        private(set) var revision = -1
        /// This editor's own undo history, cleared whenever another text is loaded.
        private let undoManager = UndoManager()

        init(editor: LibraryEditor) {
            self.editor = editor
        }

        /// Replaces the text (a different entry, or new text from disk) and starts a fresh undo
        /// history for it.
        func load(_ text: String, revision: Int) {
            self.revision = revision
            guard let textView else { return }
            if textView.string != text {
                textView.string = text
                textView.setSelectedRange(NSRange(location: 0, length: 0))
            }
            highlight()
            undoManager.removeAllActions()
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            highlight()
            editor.editText(textView.string)
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            undoManager
        }

        /// Re-colours the whole text: plain, with each blank in amber. Attribute changes are not
        /// edits, so they do not touch the undo history or the selection.
        private func highlight() {
            guard let textView, let storage = textView.textStorage else { return }
            let template = BlankTemplate(storage.string)
            storage.beginEditing()
            storage.setAttributes(Self.plainAttributes, range: NSRange(location: 0, length: storage.length))
            for occurrence in template.occurrences {
                let range = occurrence.utf16Range(in: template)
                storage.addAttributes(
                    [.foregroundColor: BlankHighlight.text, .backgroundColor: BlankHighlight.background],
                    range: NSRange(location: range.lowerBound, length: range.count)
                )
            }
            storage.endEditing()
            textView.typingAttributes = Self.plainAttributes
        }
    }
}
