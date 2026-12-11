import AppKit
import ApplicationServices
import ClickPasteCore
import CoreGraphics
import Foundation
import os

/// Intercepts Option + right-click everywhere with an active session event tap.
///
/// Only a right-mouse-down with Option alone held (see `TriggerModifiers`) is swallowed, together
/// with its matching right-mouse-up; every other right-click passes through untouched. So does an
/// Option + right-click on the Dock, which has its own Option menu (Force Quit, Relaunch). The tap is
/// only installed once the app is trusted for Accessibility (the system refuses to create it
/// otherwise), so without the permission nothing is ever swallowed.
@MainActor
final class RightClickTap {
    private let onTrigger: @MainActor () -> Void
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var swallowNextRightUp = false
    private let logger = Logger(subsystem: "com.clickpaste.app", category: "Triggers")

    /// - Parameter onTrigger: Called on the main actor, after the tap callback has returned,
    ///   each time Option + right-click is detected.
    init(onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
    }

    var isInstalled: Bool { port != nil }

    /// Creates the tap and adds it to the main run loop. Does nothing if already installed.
    @discardableResult
    func install() -> Bool {
        guard port == nil else { return true }
        let mask = (CGEventMask(1) << CGEventType.rightMouseDown.rawValue)
            | (CGEventMask(1) << CGEventType.rightMouseUp.rawValue)
        // The C callback cannot capture context, so `self` travels through `userInfo`, unretained:
        // `uninstall()` invalidates the tap before this object can go away (the app delegate owns
        // it for the app's lifetime and uninstalls it on quit).
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: rightClickTapCallback,
            userInfo: userInfo
        ) else {
            logger.error("Could not create the event tap (Accessibility permission missing?)")
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        // Main run loop, common modes: the callback runs on the main thread, also while a menu
        // is tracking. `handle(_:event:)` relies on this.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        self.port = port
        self.source = source
        logger.notice("Event tap installed: Option + right-click is live")
        return true
    }

    /// Removes the tap. Safe to call more than once.
    func uninstall() {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        port = nil
        source = nil
        swallowNextRightUp = false
    }

    /// Decides what to do with one event, from its type and modifier flags. Never blocks: the menu is scheduled, not shown, here.
    /// - Returns: `false` to swallow the event, `true` to let it through.
    fileprivate func handle(_ type: CGEventType, flags: CGEventFlags, location: CGPoint) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS switches a tap off if it is slow or on certain user input; switch it back on.
            if let port {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            // Events were missed while the tap was off, so a pending "swallow the up" is stale.
            swallowNextRightUp = false
            logger.notice("Event tap was disabled by the system (\(type.rawValue)); re-enabled")
            return true
        case .rightMouseDown:
            guard TriggerModifiers(flags).opensPointerMenuOnRightClick, !isOverDock(location) else {
                // A new click that is not ours: never swallow its up because of an earlier one.
                swallowNextRightUp = false
                return true
            }
            swallowNextRightUp = true
            // Return first; the menu runs its own tracking loop and must not run inside the tap.
            DispatchQueue.main.async { [onTrigger] in
                onTrigger()
            }
            return false
        case .rightMouseUp:
            guard swallowNextRightUp else { return true }
            swallowNextRightUp = false
            return false
        default:
            return true
        }
    }

    /// Whether the thing under `point` (global, top-left origin, as event taps report it) belongs
    /// to the Dock. Asks the accessibility system, which the tap's permission already covers.
    /// The answer is `false` when it cannot be had quickly, so a busy Dock never stalls the tap.
    private func isOverDock(_ point: CGPoint) -> Bool {
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.1)
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &element) == .success,
              let element else { return false }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return false }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock"
    }
}

private extension TriggerModifiers {
    init(_ flags: CGEventFlags) {
        self = []
        if flags.contains(.maskAlternate) { insert(.option) }
        if flags.contains(.maskCommand) { insert(.command) }
        if flags.contains(.maskControl) { insert(.control) }
        if flags.contains(.maskShift) { insert(.shift) }
    }
}

/// The event tap's C callback. It cannot capture context; the `RightClickTap` arrives in `userInfo`.
private func rightClickTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    // Only Sendable values cross into the main-actor closure below (the tap object, which is
    // main-actor isolated, the event type, its flags and its location); the CGEvent itself stays here.
    let tap = Unmanaged<RightClickTap>.fromOpaque(userInfo).takeUnretainedValue()
    let flags = event.flags
    let location = event.location
    // The tap's run loop source is on the main run loop (see `RightClickTap.install()`), so this
    // callback always runs on the main thread: asserting main-actor isolation is sound.
    let passThrough = MainActor.assumeIsolated {
        tap.handle(type, flags: flags, location: location)
    }
    return passThrough ? Unmanaged.passUnretained(event) : nil
}
