# ClickPaste

ClickPaste is a macOS menu bar utility for pasting saved text. Hold Option and right-click in any app to open a menu at the pointer; pick an entry and its text is pasted where you were working. Entries are plain text files kept in folders, and each folder becomes a submenu.

## Status

Early development. The pointer menu, the library folder and the fill-in panel for blanks work; the library window and settings are still to come.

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
