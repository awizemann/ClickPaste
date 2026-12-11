import AppKit
import ClickPasteCore

/// The app that was in front when the pointer menu opened: where a picked entry is pasted.
struct PasteTarget {
    /// `nil` if no app was in front (the paste is then refused).
    let app: NSRunningApplication?
}

/// Builds the pointer menu from a library folder and pops it up at the mouse location without
/// activating ClickPaste, so the app the user is working in stays in front.
@MainActor
final class PointerMenuPresenter: NSObject {
    private let library: () -> Folder
    private let recents: () -> [Entry]
    private let onPick: (Entry, PasteTarget) -> Void
    private let onOpenLibrary: () -> Void
    private let onOpenSettings: () -> Void
    private var isOpen = false
    private var pickedEntry: Entry?
    private var openLibraryPicked = false
    private var openSettingsPicked = false

    /// - Parameters:
    ///   - library: Returns the library to show, read each time the menu opens.
    ///   - recents: Returns the recently used entries to show on top, most recent first.
    ///   - onPick: Called after the menu has closed with the picked entry and the app that was in
    ///     front when it opened.
    ///   - onOpenLibrary: Called after the menu has closed when "Open Library…" was picked.
    ///   - onOpenSettings: Called after the menu has closed when "Settings…" was picked.
    init(library: @escaping () -> Folder, recents: @escaping () -> [Entry],
         onPick: @escaping (Entry, PasteTarget) -> Void, onOpenLibrary: @escaping () -> Void,
         onOpenSettings: @escaping () -> Void) {
        self.library = library
        self.recents = recents
        self.onPick = onPick
        self.onOpenLibrary = onOpenLibrary
        self.onOpenSettings = onOpenSettings
    }

    /// Shows the menu at the pointer. Ignored while the menu is already open.
    func show() {
        guard !isOpen else { return }
        let target = PasteTarget(app: NSWorkspace.shared.frontmostApplication)
        let root = library()
        let menu = NSMenu()
        menu.autoenablesItems = false

        let recent = recents()
        if !recent.isEmpty {
            menu.addItem(.sectionHeader(title: "Recently Used"))
            for entry in recent {
                menu.addItem(entryItem(entry))
            }
            menu.addItem(.separator())
        }
        addContents(of: root, to: menu)
        if !menu.items.isEmpty, menu.items.last?.isSeparatorItem == false {
            menu.addItem(.separator())
        }
        let openLibrary = NSMenuItem(title: "Open Library…", action: #selector(openLibraryClicked(_:)), keyEquivalent: "")
        openLibrary.target = self
        menu.addItem(openLibrary)
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettingsClicked(_:)), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)

        isOpen = true
        pickedEntry = nil
        openLibraryPicked = false
        openSettingsPicked = false
        // `popUp` runs the menu's own tracking loop and returns once it closes. With no view,
        // it does not activate this app.
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        isOpen = false

        if let entry = pickedEntry {
            pickedEntry = nil
            onPick(entry, target)
        } else if openLibraryPicked {
            openLibraryPicked = false
            onOpenLibrary()
        } else if openSettingsPicked {
            openSettingsPicked = false
            onOpenSettings()
        }
    }

    /// Root-level entries first, then each non-empty folder as a submenu.
    private func addContents(of folder: Folder, to menu: NSMenu) {
        for entry in folder.entries {
            menu.addItem(entryItem(entry))
        }
        for subfolder in folder.subfolders where !subfolder.isEmpty {
            let item = NSMenuItem(title: subfolder.name, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: subfolder.name)
            submenu.autoenablesItems = false
            addContents(of: subfolder, to: submenu)
            item.submenu = submenu
            menu.addItem(item)
        }
    }

    /// An entry's item, with a "2 blanks" style badge when its text has blanks.
    private func entryItem(_ entry: Entry) -> NSMenuItem {
        let item = NSMenuItem(title: entry.title, action: #selector(pick(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = entry
        let blankCount = BlankTemplate(entry.body).blanks.count
        if blankCount > 0 {
            item.badge = NSMenuItemBadge(string: blankCount == 1 ? "1 blank" : "\(blankCount) blanks")
        }
        return item
    }

    @objc private func pick(_ sender: NSMenuItem) {
        pickedEntry = sender.representedObject as? Entry
    }

    @objc private func openLibraryClicked(_ sender: NSMenuItem) {
        openLibraryPicked = true
    }

    @objc private func openSettingsClicked(_ sender: NSMenuItem) {
        openSettingsPicked = true
    }
}
