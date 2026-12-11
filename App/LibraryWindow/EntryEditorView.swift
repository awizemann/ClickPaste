import AppKit
import ClickPasteCore
import SwiftUI

/// The editor for the selected entry: its menu title, its text, the blanks in it, and Delete.
struct EntryEditorView: View {
    @Bindable var editor: LibraryEditor
    let blankValues: BlankValuesStore
    var focus: FocusState<LibraryFocus?>.Binding
    let onDelete: (Entry) -> Void

    /// The title as being typed, and the entry it belongs to.
    @State private var titleDraft = ""
    @State private var titleEntryID: Entry.ID?

    var body: some View {
        Group {
            if let entry = editor.selectedEntry {
                form(for: entry)
            } else {
                Text("Select an entry to edit it, or click + to make a new one.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { loadTitle() }
        .onChange(of: editor.selectedEntryID) {
            // A title typed for the previous entry is kept, not dropped.
            commitTitle()
            loadTitle()
        }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == .title, new != .title { commitTitle() }
        }
    }

    private func form(for entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                caption("Menu title")
                TextField("Menu title", text: $titleDraft)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 15, weight: .semibold))
                    .autocorrectionDisabled()
                    .focused(focus, equals: .title)
                    .onSubmit { commitTitle() }
                    .onExitCommand { titleDraft = entry.title }
                if let error = editor.titleError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                caption("Text to insert")
                EntryTextEditor(editor: editor)
                    .frame(minHeight: 150, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor)))
                Text("Write {{name}} for a blank to fill in, or {{name:default}} to suggest a value.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .layoutPriority(1)

            blanksSection

            VStack(spacing: 14) {
                Divider()
                HStack(spacing: 12) {
                    Button("Delete…", role: .destructive) { onDelete(entry) }
                    Spacer()
                    Text("Saved as \(entry.relativePath)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Each distinct blank in the text being edited, with its default and last used value.
    private var blanksSection: some View {
        let blanks = BlankTemplate(editor.draftText).blanks
        return VStack(alignment: .leading, spacing: 8) {
            caption("Blanks in this entry")
            if blanks.isEmpty {
                Text("No blanks in this entry.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 0) {
                        ForEach(Array(blanks.enumerated()), id: \.element.name) { index, blank in
                            if index > 0 { Divider() }
                            GridRow {
                                Text(blank.name)
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundStyle(Color(nsColor: BlankHighlight.text))
                                    .frame(width: 140, alignment: .leading)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                description(of: blank)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 9)
                            .padding(.horizontal, 12)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 160)
                .fixedSize(horizontal: false, vertical: true)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)))
            }
        }
    }

    private func description(of blank: Blank) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(blank.defaultValue.isEmpty ? "No suggested value" : "Suggests \(blank.defaultValue)")
            if let last = blankValues.lastValue(for: blank.name) {
                Text("Last used: \(last)")
            }
        }
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.tail)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    // MARK: Title

    private func loadTitle() {
        titleEntryID = editor.selectedEntryID
        titleDraft = editor.selectedEntry?.title ?? ""
    }

    /// Renames the entry the title belongs to if it was changed. On failure the store's error
    /// shows under the field and the field goes back to the current title.
    private func commitTitle() {
        guard let id = titleEntryID, let entry = editor.root.entry(withID: id),
              titleDraft.trimmingCharacters(in: .whitespacesAndNewlines) != entry.title else { return }
        if !editor.renameEntry(id, to: titleDraft), id == editor.selectedEntryID {
            titleDraft = entry.title
        }
    }
}
