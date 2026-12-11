/// Decides whether the welcome window opens when the app starts.
public enum WelcomePolicy {
    /// Whether to show the welcome window at launch.
    /// - Parameters:
    ///   - accessibilityGranted: Whether the Accessibility permission is granted now.
    ///   - hasSeenWelcome: Whether the welcome window has been closed before.
    ///   - forced: Whether showing it was asked for explicitly (a testing switch).
    /// - Returns: `true` when forced, when the permission is missing (the window is how the user
    ///   turns it on), or on the very first run.
    public static func showsAtLaunch(accessibilityGranted: Bool, hasSeenWelcome: Bool, forced: Bool) -> Bool {
        forced || !accessibilityGranted || !hasSeenWelcome
    }
}
