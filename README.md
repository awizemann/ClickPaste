# ClickPaste

ClickPaste is a macOS menu bar utility for pasting saved text. Hold Option and right-click in any app to open a menu at the pointer; pick an entry and its text is pasted where you were working. Entries are plain text files kept in folders, and each folder becomes a submenu.

## Status

Early development. The pointer menu, the library folder, the fill-in panel for blanks and the library window work; settings are still to come.

## Using it

Open the menu at the pointer in any app with either trigger:

- Option + right-click
- Control + Option + V

Option + right-click and the paste itself need the Accessibility permission (the app asks on first launch). Pick an entry and its text is pasted where you were typing. If the entry has blanks, a small panel asks for them first: Return inserts, Esc cancels.

## The library

The library is a folder: `~/Library/Application Support/ClickPaste/Library` (the menu bar item has "Show Library in Finder"). It is created with a few starter entries the first time the app runs. To use another folder, set the `LibraryPath` user default, for example by launching with `-LibraryPath /some/folder`.

- One `.txt` or `.md` file per entry; the file name is the menu title and the contents are the text inserted.
- Each folder becomes a submenu.
- `{{name}}` in the text is a blank you fill in before pasting; `{{name:default}}` gives it a default.

## The library window

Choose "Open Library…" from the menu bar item or the pointer menu to manage entries in one window: folders on the left (with All Entries and Recently Used), the entries of the chosen folder (or search results from the whole library) in the middle, and the selected entry's menu title and text on the right, with its blanks highlighted and listed. The window edits the same files the menu reads, so every change shows up in the menu at once. Text is saved automatically shortly after you stop typing, and when you switch entries, close the window or quit. Deleting an entry or folder moves it to the Trash. To open the window at launch, set the `OpenLibraryAtLaunch` user default (for example `-OpenLibraryAtLaunch YES`).

## Requirements

- macOS 15 or later
- Xcode with Swift 6 (developed with Xcode 27)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project

## Building

1. Install XcodeGen:

   ```sh
   brew install xcodegen
   ```

2. Optional: sign with your own Apple developer team. Copy the example config and set your team ID in it:

   ```sh
   cp Config/Local.example.xcconfig Config/Local.xcconfig
   ```

   `Config/Local.xcconfig` is not tracked by git. Without it the app is signed to run locally on your Mac.

3. Generate the Xcode project (run again whenever `project.yml` changes):

   ```sh
   xcodegen generate
   ```

4. Build and test from the command line:

   ```sh
   xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -destination 'platform=macOS' build
   xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -destination 'platform=macOS' test
   ```

   The core library can also be tested on its own:

   ```sh
   cd Packages/ClickPasteCore && swift test
   ```

   Or open `ClickPaste.xcodeproj` in Xcode and use Product > Run (Cmd-R) or Product > Test (Cmd-U).

## Layout

- `App/` – the macOS app target
- `Packages/ClickPasteCore/` – the app's core logic as a local Swift package, with its tests
- `Config/` – build settings (`Base.xcconfig`) and the optional local signing config
- `project.yml` – the XcodeGen spec the Xcode project is generated from

## Testing

Unit tests run with the `xcodebuild … test` command above.

`Tools/handtest.sh` is a scripted hand test of the things unit tests cannot reach. It builds the app, starts it on a scratch library and drives it with synthetic clicks and keys: first a scratch TextEdit document (pointer menu by click and by hotkey, pasting, clipboard restore, Recently Used, the fill-in panel, live library changes, and that ordinary right-clicks are left alone), then the library window (new entry, rename, autosave, undo, a change on disk, saving on close and on quit). It takes about two minutes, moves the pointer and types, so leave the Mac alone while it runs. It needs the Accessibility permission for the terminal you run it from, and ClickPaste and TextEdit must not already be running. Your saved ClickPaste settings are put back afterwards.

## Licence

MIT. See [LICENSE](LICENSE).
