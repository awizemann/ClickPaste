import SwiftUI

/// ClickPaste entry point: a menu bar item with no windows and no Dock icon (`LSUIElement`).
///
/// AppKit pieces (event handling, the pointer menu) will hang off an app delegate, added here with
/// `@NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate`.
@main
struct ClickPasteApp: App {
    var body: some Scene {
        MenuBarExtra("ClickPaste", systemImage: "doc.on.clipboard") {
            Button("Quit ClickPaste") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
