# ClickPaste build plan (validated 2026-12-10)

Author: Claude (Personal account), with Alan. Status: validated, awaiting go-ahead to start S1.

## What we are building

A native macOS menu bar utility. Option + right-click (or a hotkey) opens a menu at the pointer; picking an entry pastes saved text into whatever app is in front. Entries are plain text files in folders, can contain blanks (`{{name}}`, `{{name:default}}`) filled in a small panel, are managed in a library window, and sync between Macs through the app's own iCloud container. Personal tool, open source.

Already proven by the throwaway prototype (`prototype/`, tested by Alan in Safari, Terminal and Slack): catching the click in every app, showing the menu without taking focus, a fill-in panel that does not steal focus, pasting and restoring the clipboard.

Fixed decisions: XcodeGen-generated project; Swift 6.4 in Swift 6 language mode; system accent colour only (no colour of our own); design follows the canvas saved in `design/canvas/`; work on `main`, one commit per slice, never pushed without Alan saying so.

## Session goal

**By the end of this session: the prototype's behaviour rebuilt as a real, tested app that reads its entries from a folder on disk.** That is slices S1 to S5. It is done when Alan can quit the prototype, run the real app, and do everything the prototype did, with entries coming from files he can edit.

Not in this session: iCloud sync (S6), the library window (S7), settings and first-run screen and release (S8). They stay on the board.

## Slices

Each slice is one Memophant task, sized so one sub-agent can do it without touching another slice's files.

| Slice | What | Owns these paths | Needs | Can run alongside |
|---|---|---|---|---|
| S1 | Project scaffold: XcodeGen spec, app target (menu bar only), core package with the shared entry and folder types, test target, signing config, build instructions | `project.yml`, `Config/`, `App/ClickPasteApp.swift`, `Packages/ClickPasteCore/Package.swift`, `Packages/ClickPasteCore/Sources/ClickPasteCore/Model/`, `README.md`, `.gitignore` | nothing | nothing (must land first, alone) |
| S2 | Blanks: find blanks in text, fill them in, defaults, repeated names, malformed input | `Packages/ClickPasteCore/Sources/ClickPasteCore/Blanks/` and its tests | S1 | S3, S4 |
| S3 | Library store: read a folder of text files into the folder and entry tree, notice changes on disk, create/rename/move/delete (delete goes to the Trash) | `Packages/ClickPasteCore/Sources/ClickPasteCore/Library/` and its tests | S1 | S2, S4 |
| S4 | Triggers, pointer menu and paste, ported from the prototype; Accessibility permission check | `App/Triggers/`, `App/Menu/`, `App/Paste/`, `App/Permission/` | S1 | S2, S3 |
| S5 | Fill-in panel wired to S2, and the menu wired to S3's real library; remove the prototype | `App/FillIn/`, small edits in `App/Menu/` | S2, S3, S4 | nothing |
| S6 | iCloud container: prove it works for this kind of app first, then make it the default library location with a local fallback | `App/Sync/`, entitlements, `Config/` | S3, Alan's Apple developer account | S7 |
| S7 | Library window per the design | `App/LibraryWindow/` | S2, S3 | S6 |
| S8 | Settings, first-run permission screen, launch at login, license, signed and notarized release | `App/Settings/`, `App/Onboarding/`, release script | S4 | after S5 |

## Per-slice loop

1. Small grounding plan on the task (what, which files, how it is tested).
2. Build by a sub-agent. Opus for S1, S4, S5, S6 (system APIs and strict concurrency); Sonnet for S2, S3 (pure logic).
3. Real test: run the tests and, for anything a person can see, exercise it in the running app. Unit tests passing is not enough for S4 and S5; those need the three-app hand test (browser, terminal, Electron app).
4. Fresh-eyes audit by a separate sub-agent that is given the code and the task's done-criteria, not our conclusions. Its job is narrow: was the task completed, and is what was built sound. It does not go hunting for hypothetical edge cases outside the task.
5. Clean commit of only the files that slice changed. Task state updated in Memophant at each step.

## Blast radius

The repo is new with no commits, so there is no existing code to break. The real blast radius is Alan's Mac and Apple account:

| Area | What could go wrong | How we contain it |
|---|---|---|
| Right-click on the whole Mac | The click interception sits in front of every app. If it hangs or misjudges, right-clicks stall or vanish system-wide | It only ever swallows Option + right-click; the handler does no work itself and hands off immediately; it switches itself back on if macOS disables it; quitting the app removes it completely |
| Clipboard | We overwrite the clipboard for about half a second. A crash in that window, or clipboard content we cannot copy back faithfully, loses what Alan had copied | Save and restore every item and type; skip the restore if something else changed the clipboard meanwhile; mark our temporary content so clipboard managers ignore it |
| Paste lands in the wrong place | The keystroke goes to whichever app is in front at that instant | Before pasting, check the front app is still the one the menu was opened over; if not, do not paste |
| Password fields | macOS blocks our keystroke; the entry would sit on the clipboard | Detect that state, do not paste, tell the user |
| iCloud deletions | Deleting or renaming an entry on one Mac does it on every Mac | Deletes go to the Trash, never permanent; no bulk operations in v1 |
| Apple account identifiers | The bundle identifier and iCloud container name are effectively permanent once the container exists | Decide the bundle identifier before S6; nothing is registered with Apple before then |
| Accessibility permission | Granted per app and per signature. The prototype's grant does not carry over; switching between development and release signing may ask again | Expected; the first-run screen handles it. Remove the prototype's entry once it is retired |
| Managed folders | `.memory/`, `wiki/`, `design/`, `documents/`, `tasks/`, `TASKS.md` and the agent config folders are not ours to commit | Commits stage only the files a slice changed, by name; never `git add -A` |

## Potential issues, in order of how much they could cost

1. **iCloud for an app that cannot be sandboxed (S6).** We need the Accessibility permission, which rules out the sandbox. I believe an app signed with a Developer ID can still use its own iCloud container, but I have not proven it for this setup. S6 therefore starts with a small proof before anything is built on it. Fallback if it fails: a plain folder in iCloud Drive, which still syncs automatically. S3 is written against "a folder" so either answer fits.
2. **Open-source builds versus Alan's signing.** iCloud and a stable Accessibility grant both need a real signing team. Team and bundle identifier go in a local, untracked config file with a checked-in example; without it the project still builds and runs, with a local library folder and no sync.
3. **Swift 6 strict concurrency against old C-style system APIs** (click interception, global hotkey). The prototype dodged this by using the older language mode. S4 must do it properly; this is why S4 gets Opus and an audit focused on it.
4. **Toolchain is new.** Xcode 27 and Swift 6.4 with XcodeGen 2.46.0. S1 proves the generated project builds and tests before any other slice starts. If XcodeGen lags, we pin what works and note it.
5. **Files iCloud has not downloaded yet, and conflict copies.** Small text files rarely hit this, but the library must not show a broken entry. Handled in S6, not earlier.
6. **Two sources of truth for design.** The canvas is the master; `design/canvas/` is a copy. Re-copy after design changes.
7. **Gaps in the design:** dark mode drawings, empty states, hotkey recorder, error states. S7 and S8 will need them first.

## Open decisions for Alan

- **Bundle identifier.** Proposed: `com.wizemann.ClickPaste`. Can change freely until S6.
- **Oldest macOS supported.** Proposed: macOS 15.
- **License** (needed by S8). Proposed: MIT.

## Cleanup owed

- `prototype/` and its log at `~/Library/Logs/ClickPastePrototype.log`: removed in S5 once the real app matches it.
- The prototype's Accessibility entry in System Settings: Alan removes it (a security setting).
- Scratch copy of the design files in the session scratchpad: removed at session end.
- No branches or worktrees exist beyond `main`; any created for a slice are removed when that slice is committed.
