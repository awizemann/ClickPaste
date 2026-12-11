import AppKit
import ClickPasteCore
import SwiftUI

/// The welcome window's contents: what ClickPaste does, how to open the menu, and the
/// Accessibility permission step with its live status.
struct WelcomeView: View {
    let permission: AccessibilityPermission
    let settings: SettingsStore
    let onOpenLibrary: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to ClickPaste")
                        .font(.title2.bold())
                    Text("ClickPaste keeps text you use often and pastes it where you are typing, from a menu at the pointer.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("How to use it")
                Step(number: 1, text: openMenuText)
                Step(number: 2, text: "Pick an entry. Its text is pasted where you were typing.")
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("One permission")
                Text("ClickPaste needs the Accessibility permission to notice Option + right-click and to paste for you. It does not read what you type.")
                    .fixedSize(horizontal: false, vertical: true)
                if !permission.isGranted {
                    Text("Open System Settings, go to Privacy & Security, then Accessibility, and switch on ClickPaste.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if permission.isGranted {
                        Label("Permission granted. You are all set.", systemImage: "checkmark.circle")
                    } else {
                        Label("Waiting for permission", systemImage: "clock")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open System Settings…") {
                            permission.requestAccess()
                        }
                    }
                }
                .accessibilityElement(children: .contain)
            }

            Divider()

            HStack {
                Spacer()
                Button("Open Library", action: onOpenLibrary)
                Button("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    private var openMenuText: String {
        let shortcut = settings.hotKey.displayString
        if settings.rightClickTriggerEnabled {
            return "Hold Option and right-click anywhere, or press \(shortcut), to open your menu at the pointer."
        }
        return "Press \(shortcut) anywhere to open your menu at the pointer."
    }
}

private struct SectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One numbered step.
private struct Step: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number).")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
