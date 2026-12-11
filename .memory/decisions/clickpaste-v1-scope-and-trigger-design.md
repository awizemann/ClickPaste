---
title: ClickPaste v1 scope and trigger design
type: note
permalink: clickpaste/decisions/clickpaste-v1-scope-and-trigger-design
tags: [scope, v1, prototype, icloud]
created: 2026-12-10
updated: 2026-12-11
---

ClickPaste is Alan's personal, open-source Mac menu bar utility for inserting saved text (prompts, notes, signatures, commands with variables) anywhere. Decided 2026-12-10 after comparing Raycast, Alfred, TextExpander, Espanso, BetterTouchTool, Keyboard Maestro and Clipy: none is a clean mouse-first fit, so we build. A throwaway prototype lives in `prototype/` to test the two risky behaviours (catching Option + right-click in every app; a fill-in panel that does not steal focus) before the real app is started. Prototype result (2026-12-10): both risks passed. Alan tested in Safari, Terminal and Slack (an Electron app); the log shows 9 of 9 pastes landed in the app that was in front when the menu opened, the fill-in panel took typing in all 4 uses while the target app stayed in front, the clipboard was restored every time, and the system never disabled the event tap. Techniques to carry into the real app: an active session event tap that swallows Option + right mouse down and up; `NSMenu.popUp` at the pointer without activating our app; an `NSPanel` with the non-activating style that overrides `canBecomeKey`. Gotcha: `NSApp.isActive` reports true while that panel has the keyboard even though the target app stays frontmost, so judge focus by `NSWorkspace.frontmostApplication`, not `isActive`.

## Observations
- [decision] Primary trigger is Option + right-click opening our own menu at the pointer; a global hotkey is the secondary trigger. macOS does not allow adding items to every app's native right-click menu, and replacing plain right-click was rejected #trigger
- [decision] Insertion is clipboard plus a synthetic Cmd+V, then the previous clipboard is restored; commands never get a trailing newline so they do not auto-run #insertion
- [decision] Library is plain files, one per entry, folder = submenu, with {{name}} and {{name:default}} placeholders filled in a small panel before pasting #storage #variables
- [constraint] Alan requires iCloud sync so the same entry files appear on every Mac under one Apple account; decided 2026-12-10: use the app's own iCloud container (ClickPaste appears as its own app folder in iCloud Drive and syncs automatically), not a hand-made folder. Cost accepted: the iCloud capability is tied to Alan's Apple developer team, so people building from source must set their own team or fall back to a local folder #icloud
- [constraint] Out of scope for v1: abbreviation expansion while typing, clipboard history, rich text and images, secrets. Needs the Accessibility permission, so direct notarized distribution rather than the Mac App Store #scope


## Build and design decisions (2026-12-10)

- [decision] The Xcode project is generated with XcodeGen from a checked-in spec, so the project file itself is not committed and open-source builds are one command #build
- [decision] Swift 6.4 in Swift 6 language mode (strict concurrency checking on) #build
- [fact] The interface design lives on a Claude design canvas, "ClickPaste app design": https://claude.ai/artifact/NXCjQBpFPJUs1kxi6dJ7Ts — five screens: library window, settings, menu at the pointer, fill-in panel, first-run permission. Standalone Claude Design closed in December 2026; design is now done inside Claude #design

- [decision] The app uses the Mac's system accent colour only, never a colour of its own (Alan, 2026-12-10); details in the design tier note "ClickPaste app design" #accent
- [fact] The validated build plan (eight slices S1 to S8, blast radius, known risks, session goal of S1 to S5) is at documents/plans/clickpaste-build-plan.md; the Memophant task board mirrors its slices #plan


## Confirmed by Alan on 2026-12-11

- [decision] Bundle identifier is `com.clickpaste.app` (replaces the earlier proposal `com.wizemann.ClickPaste`); the iCloud container in slice S6 should follow it (`iCloud.com.clickpaste.app`)
- [decision] Minimum system is macOS 15
- [decision] Licence is MIT (LICENSE file at the repo root, copyright Alan Wizemann)
- [decision] Next slice is S8 (settings, first run, release), starting with an app icon; iCloud (S6) comes after

## Relations
- relates_to [[clickpaste/operations/testing-clickpaste-by-hand-and-by-script]]
