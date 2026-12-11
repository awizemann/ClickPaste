import Observation
import ServiceManagement

/// "Open at login", backed by `SMAppService.mainApp`. The state is always read from the service;
/// it is not stored separately.
@MainActor
@Observable
final class LoginItem {
    /// The service's status as last read.
    private(set) var status: SMAppService.Status = .notRegistered
    /// The error from the last register or unregister attempt, or `nil`.
    private(set) var errorText: String?

    /// Whether the app opens at login (registered, or registered and waiting for the user's approval).
    var isEnabled: Bool { status == .enabled || status == .requiresApproval }

    /// Whether the user still has to allow it in System Settings > General > Login Items.
    var needsApproval: Bool { status == .requiresApproval }

    /// Reads the current status from the service.
    func refresh() {
        status = SMAppService.mainApp.status
    }

    /// Registers or unregisters the app as a login item; on failure the error is kept for display.
    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        refresh()
    }
}
