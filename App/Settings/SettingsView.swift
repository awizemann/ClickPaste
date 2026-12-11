import ClickPasteCore
import SwiftUI

/// The contents of the Settings window: a grouped native form.
struct SettingsView: View {
    let store: SettingsStore
    let shortcut: ShortcutSetting
    let loginItem: LoginItem
    let updater: AppUpdater
    let permission: AccessibilityPermission
    /// Where the library is; shown in the Library section.
    let libraryPlacement: LibraryPlacement
    /// Called after the Option + right-click toggle changed (the setting is already stored).
    let onRightClickTriggerChanged: () -> Void
    let onShowLibraryInFinder: () -> Void

    /// Mirrors the updater's own setting so the toggle redraws; written back on change.
    @State private var checksForUpdates = false

    /// The app's version as shown, for example "0.2.0".
    private static var versionText: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        Form {
            Section("Triggers") {
                Toggle("Open the menu with Option + right-click", isOn: Binding(
                    get: { store.rightClickTriggerEnabled },
                    set: { enabled in
                        store.setRightClickTriggerEnabled(enabled)
                        onRightClickTriggerChanged()
                    }
                ))
                LabeledContent {
                    ShortcutRecorderView(shortcut: shortcut)
                } label: {
                    Text("Keyboard shortcut")
                    if let message = shortcutNote {
                        Text(message)
                    }
                }
            }

            Section("General") {
                Toggle(isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                )) {
                    Text("Open at login")
                    if let error = loginItem.errorText {
                        Text(error)
                    } else if loginItem.needsApproval {
                        Text("Allow ClickPaste in System Settings > General > Login Items.")
                    }
                }
            }

            if updater.isAvailable {
                Section("Updates") {
                    Toggle("Check for updates automatically", isOn: $checksForUpdates)
                        .onChange(of: checksForUpdates) { _, enabled in
                            updater.checksAutomatically = enabled
                        }
                    LabeledContent("Version \(Self.versionText)") {
                        Button("Check Now…") { updater.checkForUpdates() }
                    }
                }
            }

            Section("Permission") {
                LabeledContent {
                    if permission.isGranted {
                        Label("Granted", systemImage: "checkmark.circle")
                    } else {
                        Button("Open System Settings…") {
                            permission.requestAccess()
                        }
                    }
                } label: {
                    Text("Accessibility")
                    Text("Needed to notice Option + right-click and to paste for you.")
                }
            }

            Section("Library") {
                LabeledContent {
                    Button("Show in Finder", action: onShowLibraryInFinder)
                } label: {
                    Text("Library folder")
                    Text(libraryLocationText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(libraryPlacement.url.path)
                    if let caption = libraryCaption {
                        Text(caption)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            loginItem.refresh()
            checksForUpdates = updater.checksAutomatically
        }
        .onDisappear { shortcut.cancelRecording() }
    }

    /// Where the library is, as shown: "iCloud Drive › ClickPaste" in iCloud, else the folder path.
    private var libraryLocationText: String {
        if case .iCloud = libraryPlacement { return "iCloud Drive › ClickPaste" }
        return libraryPlacement.url.path
    }

    /// One line on whether the library syncs, or `nil` for a folder given by hand.
    private var libraryCaption: String? {
        switch libraryPlacement {
        case .iCloud: "Syncs to your other Macs signed in to the same Apple Account."
        case .local(_, .signedOut): "On this Mac only. Sign in to iCloud Drive to sync."
        case .local(_, .notInThisBuild): "On this Mac only. This build was made without iCloud."
        case .custom: nil
        }
    }

    /// The note under "Keyboard shortcut": the recorder's own message, else a warning when the
    /// current shortcut could not be registered.
    private var shortcutNote: String? {
        if let message = shortcut.message { return message }
        if shortcut.isUnavailable {
            return "\(shortcut.hotKey.displayString) could not be registered; another app may be using it."
        }
        return nil
    }
}

/// Shows the current shortcut; click it to record a new one, Esc to cancel. "Reset" puts back
/// Control + Option + V.
struct ShortcutRecorderView: View {
    let shortcut: ShortcutSetting

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if shortcut.isRecording {
                    shortcut.cancelRecording()
                } else {
                    shortcut.startRecording()
                }
            } label: {
                Text(title)
                    .monospacedDigit()
                    .frame(minWidth: 96)
            }
            .help(shortcut.isRecording ? "Press the new shortcut, or Esc to cancel" : "Click to record a new shortcut")
            .accessibilityLabel("Keyboard shortcut")
            .accessibilityValue(shortcut.isRecording ? "Recording" : shortcut.hotKey.displayString)

            if shortcut.hotKey != .default {
                Button("Reset") {
                    shortcut.reset()
                }
                .controlSize(.small)
            }
        }
    }

    private var title: String {
        guard shortcut.isRecording else { return shortcut.hotKey.displayString }
        return shortcut.heldModifiers.isEmpty ? "Type shortcut…" : shortcut.heldModifiers.symbols + "…"
    }
}
