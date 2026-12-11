import AppKit
import Sparkle

/// Keeps ClickPaste up to date with Sparkle: checks the update feed in the background, and
/// installs new builds that carry the project's update signature.
///
/// Only release builds update themselves. A debug build has no updater, so a copy built while
/// developing is never replaced by a published one.
@MainActor
final class AppUpdater: NSObject, SPUUpdaterDelegate {
    /// The update feed: `appcast.xml` at the root of the repository's main branch, written by
    /// `Tools/release.sh`. Given here rather than in Info.plist because that file is run through
    /// the C preprocessor, which would read the "//" in a URL as the start of a comment.
    nonisolated static let feedURL = "https://raw.githubusercontent.com/awizemann/ClickPaste/main/appcast.xml"

    private var controller: SPUStandardUpdaterController?

    override init() {
        super.init()
        #if !DEBUG
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        #endif
    }

    /// Whether this build can update itself (release builds only).
    var isAvailable: Bool { controller != nil }

    /// Whether ClickPaste looks for updates by itself, about once a day.
    var checksAutomatically: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Looks for an update now and shows the result. ClickPaste is a menu bar app, so it is
    /// brought to the front first; otherwise the update window could open behind other apps.
    func checkForUpdates() {
        guard let controller else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    nonisolated func feedURLString(for updater: SPUUpdater) -> String? {
        Self.feedURL
    }
}
