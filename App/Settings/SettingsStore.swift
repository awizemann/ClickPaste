import ClickPasteCore
import Foundation
import Observation

/// The app's own preferences, read from and written to UserDefaults in one place.
@MainActor
@Observable
final class SettingsStore {
    /// UserDefaults keys.
    enum Key {
        static let hotKey = "HotKey"
        static let rightClickTriggerEnabled = "RightClickTriggerEnabled"
        static let hasSeenWelcome = "HasSeenWelcome"
        /// Testing switch: open the Settings window at launch (`-OpenSettingsAtLaunch YES`).
        static let openSettingsAtLaunch = "OpenSettingsAtLaunch"
        /// Testing switch: show the welcome window at launch (`-ShowWelcomeAtLaunch YES`).
        static let showWelcomeAtLaunch = "ShowWelcomeAtLaunch"
    }

    /// The pointer menu's keyboard shortcut as last set (it may have failed to register).
    private(set) var hotKey: HotKey
    /// Whether Option + right-click opens the pointer menu.
    private(set) var rightClickTriggerEnabled: Bool
    /// Whether the welcome window has been closed before.
    private(set) var hasSeenWelcome: Bool

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hotKey = HotKey(propertyList: defaults.object(forKey: Key.hotKey))
        rightClickTriggerEnabled = defaults.object(forKey: Key.rightClickTriggerEnabled) as? Bool ?? true
        hasSeenWelcome = defaults.bool(forKey: Key.hasSeenWelcome)
    }

    var openSettingsAtLaunch: Bool { defaults.bool(forKey: Key.openSettingsAtLaunch) }
    var showWelcomeAtLaunch: Bool { defaults.bool(forKey: Key.showWelcomeAtLaunch) }

    func setHotKey(_ hotKey: HotKey) {
        self.hotKey = hotKey
        if hotKey == .default {
            defaults.removeObject(forKey: Key.hotKey)
        } else {
            defaults.set(hotKey.propertyList, forKey: Key.hotKey)
        }
    }

    func setRightClickTriggerEnabled(_ enabled: Bool) {
        rightClickTriggerEnabled = enabled
        defaults.set(enabled, forKey: Key.rightClickTriggerEnabled)
    }

    func markWelcomeSeen() {
        guard !hasSeenWelcome else { return }
        hasSeenWelcome = true
        defaults.set(true, forKey: Key.hasSeenWelcome)
    }
}
