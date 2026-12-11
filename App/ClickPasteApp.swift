import SwiftUI

/// ClickPaste entry point: a menu bar item with no windows and no Dock icon (`LSUIElement`).
///
/// AppKit pieces (event handling, the pointer menu) hang off `AppDelegate`.
@main
struct ClickPasteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("ClickPaste", systemImage: "doc.on.clipboard") {
            PermissionStatusMenuItems(permission: appDelegate.permission, settings: appDelegate.settings)
            Divider()
            Button("Open Library…") {
                appDelegate.openLibrary()
            }
            Button("Show Library in Finder") {
                appDelegate.library.showInFinder()
            }
            Button("Settings…") {
                appDelegate.openSettings()
            }
            .keyboardShortcut(",")
            if appDelegate.updater.isAvailable {
                Button("Check for Updates…") {
                    appDelegate.updater.checkForUpdates()
                }
            }
            Divider()
            Button("Quit ClickPaste") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
