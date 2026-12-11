import SwiftUI

/// The top of the menu bar item's menu: a disabled status line, plus a way to the Accessibility
/// settings while the permission is missing.
struct PermissionStatusMenuItems: View {
    let permission: AccessibilityPermission
    let settings: SettingsStore

    var body: some View {
        if permission.isGranted {
            if settings.rightClickTriggerEnabled {
                Text("Ready: Option + right-click or \(settings.hotKey.displayString)")
            } else {
                Text("Ready: \(settings.hotKey.displayString)")
            }
        } else {
            Text("Needs Accessibility permission")
            Button("Open Accessibility Settings…") {
                permission.requestAccess()
            }
        }
    }
}
