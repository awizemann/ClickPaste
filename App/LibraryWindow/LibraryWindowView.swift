import ClickPasteCore
import SwiftUI

/// Which text field in the library window has keyboard focus.
enum LibraryFocus: Hashable {
    case title
    case folderName
}

/// Something waiting for the user to confirm moving it to the Trash.
enum PendingDeletion: Identifiable {
    case entry(Entry)
    case folder(Folder)

    var id: String {
        switch self {
        case .entry(let entry): "entry:" + entry.id
        case .folder(let folder): "folder:" + folder.id
        }
    }

    var title: String {
        switch self {
        case .entry(let entry): "Move “\(entry.title)” to the Trash?"
        case .folder(let folder): "Move “\(folder.name)” to the Trash?"
        }
    }

    var message: String {
        switch self {
        case .entry:
            return "You can put it back from the Trash in Finder."
        case .folder(let folder):
            let count = folder.allEntries.count
            let contents = switch count {
            case 0: "It contains no entries."
            case 1: "It contains 1 entry, which goes to the Trash with it."
            default: "It contains \(count) entries, which go to the Trash with it."
            }
            return contents + " You can put it back from the Trash in Finder."
        }
    }
}

/// The library window: folders, the entries in the chosen folder, and the editor.
struct LibraryWindowView: View {
    @Bindable var editor: LibraryEditor
    let blankValues: BlankValuesStore
    /// Whether the library is in iCloud; shown at the foot of the sidebar.
    let inICloud: Bool

    @FocusState private var focus: LibraryFocus?
    @State private var pendingDeletion: PendingDeletion?

    var body: some View {
        NavigationSplitView {
            LibrarySidebar(editor: editor, focus: $focus, inICloud: inICloud) { pendingDeletion = .folder($0) }
                // No toolbar: the window keeps a plain title bar, as in the design.
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 180, ideal: 216, max: 320)
        } content: {
            EntryListColumn(editor: editor, focus: $focus) { pendingDeletion = .entry($0) }
                .navigationSplitViewColumnWidth(min: 220, ideal: 292, max: 420)
        } detail: {
            EntryEditorView(editor: editor, blankValues: blankValues, focus: $focus) {
                pendingDeletion = .entry($0)
            }
            .frame(minWidth: 360)
        }
        .alert(
            pendingDeletion?.title ?? "",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            presenting: pendingDeletion
        ) { item in
            Button("Move to Trash", role: .destructive) { delete(item) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(item.message)
        }
        .alert(
            "The library could not be changed",
            isPresented: Binding(get: { editor.lastError != nil }, set: { if !$0 { editor.lastError = nil } }),
            presenting: editor.lastError
        ) { _ in
            Button("OK") {}
        } message: { error in
            Text(error.message)
        }
        .alert(
            "Your text was kept",
            isPresented: Binding(get: { editor.notice != nil }, set: { if !$0 { editor.notice = nil } }),
            presenting: editor.notice
        ) { _ in
            Button("OK") {}
        } message: { notice in
            Text(notice)
        }
    }

    private func delete(_ item: PendingDeletion) {
        switch item {
        case .entry(let entry): editor.deleteEntry(entry.id)
        case .folder(let folder): editor.deleteFolder(folder.id)
        }
    }
}

// MARK: Sidebar

/// All Entries, Recently Used and the folders, with "New Folder" and where the library is kept.
private struct LibrarySidebar: View {
    @Bindable var editor: LibraryEditor
    var focus: FocusState<LibraryFocus?>.Binding
    let inICloud: Bool
    let onDelete: (Folder) -> Void

    @State private var folderNameDraft = ""

    var body: some View {
        List(selection: Binding(get: { editor.sidebarSelection }, set: { if let item = $0 { editor.selectSidebar(item) } })) {
            Section {
                SidebarRow(title: "All Entries", systemImage: "tray.full", count: editor.root.allEntries.count)
                    .tag(LibrarySidebarItem.allEntries)
                SidebarRow(title: "Recently Used", systemImage: "clock", count: editor.recentEntries.count)
                    .tag(LibrarySidebarItem.recentlyUsed)
            }
            Section("Folders") {
                OutlineGroup(editor.root.subfolders, children: \.outlineChildren) { folder in
                    folderRow(folder)
                        .tag(LibrarySidebarItem.folder(folder.id))
                        .contextMenu {
                            Button("Rename") { editor.renamingFolderID = folder.id }
                            Button("Delete…") { onDelete(folder) }
                        }
                }
                Button {
                    editor.newFolder()
                } label: {
                    Label("New Folder", systemImage: "plus")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                Label(inICloud ? "Stored in iCloud Drive" : "Stored on this Mac",
                      systemImage: inICloud ? "icloud" : "internaldrive")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
        }
        .onChange(of: editor.renamingFolderID) { _, renaming in
            guard let renaming, let folder = editor.root.folder(withID: renaming) else { return }
            folderNameDraft = folder.name
            Task { @MainActor in focus.wrappedValue = .folderName }
        }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == .folderName, new != .folderName { commitFolderName() }
        }
    }

    @ViewBuilder
    private func folderRow(_ folder: Folder) -> some View {
        if editor.renamingFolderID == folder.id {
            TextField("Folder name", text: $folderNameDraft)
                .focused(focus, equals: .folderName)
                .autocorrectionDisabled()
                .onSubmit { commitFolderName() }
                .onExitCommand { editor.renamingFolderID = nil }
        } else {
            SidebarRow(title: folder.name, systemImage: "folder", count: folder.entries.count)
        }
    }

    private func commitFolderName() {
        guard let id = editor.renamingFolderID else { return }
        editor.renameFolder(id, to: folderNameDraft)
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let count: Int

    var body: some View {
        HStack {
            Label(title, systemImage: systemImage)
                .lineLimit(1)
            Spacer()
            Text(count, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

private extension Folder {
    /// Subfolders for an outline: `nil` when there are none, so no disclosure triangle shows.
    var outlineChildren: [Folder]? { subfolders.isEmpty ? nil : subfolders }
}

// MARK: Entry list

/// The search field, the New Entry button and the entries to choose from.
private struct EntryListColumn: View {
    @Bindable var editor: LibraryEditor
    var focus: FocusState<LibraryFocus?>.Binding
    let onDelete: (Entry) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                SearchField(text: $editor.searchText, prompt: "Search")
                Button {
                    if editor.newEntry() != nil {
                        Task { @MainActor in focus.wrappedValue = .title }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .help("New Entry")
                .accessibilityLabel("New Entry")
                .keyboardShortcut("n", modifiers: .command)
            }
            .padding(12)
            Divider()
            let entries = editor.entries
            List(selection: Binding(get: { editor.selectedEntryID }, set: { editor.select($0) })) {
                ForEach(entries) { entry in
                    EntryRow(entry: entry)
                        .tag(entry.id)
                        .contextMenu { contextMenu(for: entry) }
                }
            }
            .overlay {
                if entries.isEmpty {
                    Text(editor.isSearching ? "No Matches" : "No Entries")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func contextMenu(for entry: Entry) -> some View {
        Button("Rename") {
            editor.select(entry.id)
            Task { @MainActor in focus.wrappedValue = .title }
        }
        Menu("Move to") {
            let current = Self.folderPath(of: entry)
            Button("Top Level") { editor.moveEntry(entry.id, toFolder: "") }
                .disabled(current.isEmpty)
            Divider()
            ForEach(editor.root.allSubfolders) { folder in
                Button(folder.relativePath) { editor.moveEntry(entry.id, toFolder: folder.id) }
                    .disabled(folder.id == current)
            }
        }
        Divider()
        Button("Delete…") { onDelete(entry) }
    }

    private static func folderPath(of entry: Entry) -> String {
        guard let slash = entry.relativePath.lastIndex(of: "/") else { return "" }
        return String(entry.relativePath[..<slash])
    }
}

private struct EntryRow: View {
    let entry: Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.title)
                .fontWeight(.semibold)
                .lineLimit(1)
            Text(preview)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.vertical, 3)
    }

    /// The start of the text on one line.
    private var preview: String {
        let start = entry.body.prefix(200)
        return start.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
