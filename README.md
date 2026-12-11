<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="ClickPaste app icon">
</p>

<h1 align="center">ClickPaste</h1>

<p align="center">
  <strong>Your saved text, one right-click away, in any Mac app.</strong><br>
  Hold Option and right-click, pick an entry, and it is pasted where you were typing.
</p>

<p align="center">
  <a href="https://github.com/awizemann/ClickPaste/releases/latest"><img src="https://img.shields.io/github/v/release/awizemann/ClickPaste?label=download" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-15+-blue" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT licence">
</p>

<p align="center">
  <img src="assets/screenshots/menu.png" width="412" alt="The ClickPaste menu open at the pointer, showing folders as submenus">
</p>

ClickPaste is a small menu bar app for the text you type again and again: prompts, replies, signatures, shell commands. It keeps them as plain text files in folders, and puts them in a menu that opens at your pointer in whatever app you are using.

## What it does

- **Opens where you are.** Option + right-click, or a keyboard shortcut (Control + Option + V until you change it), opens the menu at the pointer in any app. Ordinary right-clicks are left alone.
- **Pastes for you.** Pick an entry and its text goes in at the cursor. Whatever was on your clipboard is put back afterwards.
- **Fills in the blanks.** Write `{{name}}` in an entry and ClickPaste asks for it before pasting. `{{name:default}}` suggests a value, and the last value you used is remembered.
- **Plain files, your folders.** One `.txt` or `.md` file per entry. The file name is the menu title, each folder is a submenu. Edit them in the app or in any editor; changes show up in the menu at once.
- **Syncs through iCloud.** With iCloud on, the library lives in iCloud Drive and is the same on every Mac signed in to your Apple Account.
- **Stays out of the way.** No Dock icon, no window unless you ask for one, and it uses your Mac's accent colour.

## A quick tour

### Blanks

An entry such as `find {{folder:.}} -type f -size +{{size:100M}}` opens a small panel before it is pasted. The app you were working in stays in front; Return inserts and Esc cancels.

<p align="center">
  <img src="assets/screenshots/fill-in.png" width="552" alt="The fill-in panel asking for the folder and size blanks of a command, with a live preview">
</p>

### The library window

Choose "Open Library…" from the menu to manage everything in one place: folders on the left, entries in the middle, the selected entry's title and text on the right with its blanks highlighted. Text is saved as you type, and deleting moves things to the Trash.

<p align="center">
  <img src="assets/screenshots/library.png" width="780" alt="The library window with folders, a list of entries and an editor showing highlighted blanks">
</p>

### Settings

Switch the Option + right-click trigger on or off, record your own keyboard shortcut, open ClickPaste at login, and see where your library is kept.

<p align="center">
  <img src="assets/screenshots/settings.png" width="420" alt="The Settings window with triggers, open at login, the Accessibility permission and the library location">
</p>

## Getting it

**[Download the latest version](https://github.com/awizemann/ClickPaste/releases/latest)**. Unzip it and move ClickPaste to your Applications folder. You need macOS 15 or later.

The download is signed and notarised by Apple, and it keeps itself up to date from then on. If you would rather build it yourself, see [Building](#building).

### The one permission

ClickPaste needs the **Accessibility** permission, for two things only: noticing Option + right-click, and pressing Command + V for you. On first launch a welcome window explains this and opens the right page of System Settings. The keyboard shortcut works even before you grant it.

If a paste cannot happen (the permission is missing, you switched apps, or you are in a password field), a short notice near the pointer says why. ClickPaste never types into password fields.

## Your library

- One `.txt` or `.md` file per entry. The file name is the menu title; the contents are what gets pasted.
- Each folder becomes a submenu.
- `{{name}}` is a blank; `{{name:default}}` is a blank with a suggested value.
- A few starter entries are written the first time, so the menu is not empty.

Where it lives:

| Situation | Library folder |
| --- | --- |
| Built with iCloud, Mac signed in to iCloud Drive | iCloud Drive › ClickPaste |
| Otherwise | `~/Library/Application Support/ClickPaste/Library` |

Settings shows which one is in use, and the menu bar item has "Show Library in Finder".

### iCloud sync

- The first Mac to use iCloud copies its local library in. The local folder is left as it was.
- A Mac that joins later uses what is already in iCloud and leaves its own local folder untouched.
- If two Macs change the same entry at the same moment, both texts are kept: the other version appears as a separate entry called "Title (from Computer name)".

## Building

You need Xcode with Swift 6 (developed with Xcode 27) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
```

```sh
xcodegen generate
```

```sh
xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -destination 'platform=macOS' build
```

Or open `ClickPaste.xcodeproj` in Xcode and press Cmd-R. Run `xcodegen generate` again whenever `project.yml` changes.

Out of the box the app is signed to run on your own Mac and keeps its library in the local folder.

### Signing with your own team, and iCloud

Copy the example config and fill it in. `Config/Local.xcconfig` is not tracked by git.

```sh
cp Config/Local.example.xcconfig Config/Local.xcconfig
```

- Set `DEVELOPMENT_TEAM` to your Apple developer team. Signing with a team also means macOS keeps the Accessibility permission across rebuilds.
- For iCloud sync, switch on the `CODE_SIGN_ENTITLEMENTS` line. This needs a paid developer team, and your Apple account added in Xcode > Settings > Accounts. Xcode registers an iCloud container for your bundle identifier the first time you build with `-allowProvisioningUpdates` (or from the Xcode window).
- If you are not the original author, also set your own `PRODUCT_BUNDLE_IDENTIFIER`; the iCloud container follows it.

### Updates

Release builds update themselves with [Sparkle](https://sparkle-project.org): about once a day ClickPaste reads `appcast.xml` from this repository and installs a newer build if there is one. Only builds signed with the project's update key are accepted. "Check for Updates…" in the menu bar item checks at once, and Settings has a switch for the automatic check. Builds made for development (the Debug configuration) never update themselves.

### A notarised build

`Tools/release.sh` produces a Developer ID signed, notarised and stapled app plus a zip, in `build/release/`. It needs a Developer ID Application certificate in your keychain and a `notarytool` keychain profile; the script's header explains the one-time setup.

```sh
NOTARY_PROFILE=<your-profile-name> Tools/release.sh
```

Before running it, raise the version in `Config/Base.xcconfig` and write the release notes in `ReleaseNotes/<version>.md`; the script refuses to run without them, and they appear in the update window and on the GitHub release.

The script also signs the zip for Sparkle and rewrites `appcast.xml`, then prints the two commands that publish the update: a GitHub release with the zip, and a push of `appcast.xml`. The signing key lives in the login keychain; a fork needs its own key and its own feed address (see the script's header and `App/Updates/AppUpdater.swift`).

## Development

Layout:

- `App/`: the macOS app target
- `Packages/ClickPasteCore/`: the app's logic as a local Swift package, with its tests
- `Config/`: build settings, the iCloud entitlements, and the optional local signing config
- `Tools/`: the scripted hand test, the release script and the icon generator
- `project.yml`: the XcodeGen spec the Xcode project is generated from

Unit tests:

```sh
xcodebuild -project ClickPaste.xcodeproj -scheme ClickPaste -destination 'platform=macOS' test
```

`Tools/handtest.sh` is a scripted hand test of what unit tests cannot reach. It builds the app, starts it on a scratch library and drives it with real clicks and keys against a scratch TextEdit document and the library window. It takes about two minutes and moves the pointer, so leave the Mac alone while it runs. It needs the Accessibility permission for the terminal you run it from, and ClickPaste and TextEdit must not already be running.

Launch arguments that help while developing:

| Argument | Effect |
| --- | --- |
| `-LibraryPath <folder>` | Use this folder as the library |
| `-ICloudFolderPath <folder>` | Treat this folder as the iCloud folder |
| `-OpenLibraryAtLaunch YES` | Open the library window at launch |
| `-OpenSettingsAtLaunch YES` | Open the Settings window at launch |
| `-ShowWelcomeAtLaunch YES` | Show the welcome window at launch |
| `-HasSeenWelcome YES` | Do not show the welcome window |

## Licence

MIT. See [LICENSE](LICENSE).
