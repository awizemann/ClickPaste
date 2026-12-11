import SwiftUI

/// The top of the menu bar item's menu: a disabled status line, plus a way to the Accessibility
/// settings while the permission is missing.
struct PermissionStatusMenuItems: View {
    let permission: AccessibilityPermission

    var body: some View {
        if permission.isGranted {
            Text("Ready: Option + right-click or \(HotKeyTrigger.combination.displayString)")
        } else {
            Text("Needs Accessibility permission")
            Button("Open Accessibility Settings…") {
                permission.openSettings()
            }
        }
    }
}
