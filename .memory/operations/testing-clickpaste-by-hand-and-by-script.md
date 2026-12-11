---
title: Testing ClickPaste by hand and by script
type: note
permalink: clickpaste/operations/testing-clickpaste-by-hand-and-by-script
tags: [testing, accessibility, signing, handtest]
source_paths: [Tools/handtest.sh, Tools/HandTest/main.swift, Config/Base.xcconfig, App/Library/LibraryLocation.swift]
source_paths_inferred: false
source_sha: 09404498831eceb78d27c7f4e375387bedd1c42c
created: 2026-12-11
updated: 2026-12-11
---

How the parts of ClickPaste that unit tests cannot reach (click interception, the pointer menu, pasting, the fill-in panel) are tested, and the signing facts that affect it. Learned 2026-12-10/11 while building slices S4 and S5.

## Observations
- [fact] A ClickPaste binary launched directly from a shell (path/to/ClickPaste.app/Contents/MacOS/ClickPaste) inherits the Accessibility permission of the app that owns the shell, so agents can test the live click interception and paste without anyone granting the permission to ClickPaste itself; it also means the interception is live on the whole Mac while that process runs #accessibility
- [convention] Tools/handtest.sh is the real test for trigger, menu, paste, recents, fill-in and live library changes: it builds the app, runs it on a scratch library given by the launch argument -LibraryPath, drives a scratch TextEdit document with synthetic clicks and keys, and restores the app's saved defaults afterwards; ClickPaste and TextEdit must not already be running #handtest
- [gotcha] To prove an ordinary right-click reached the target app, the script uses TextEdit's own context menu (type-select Paste, Return) and checks the document; reading menus through the accessibility tree returned nothing and was unreliable, as was listing windows with CGWindowListCopyWindowInfo #handtest
- [fact] Config/Local.xcconfig (untracked) holds the development team so builds are signed with it and hardened runtime is on; without it builds are ad-hoc signed, hardened runtime is off, and a normally launched app would lose its Accessibility grant on every rebuild #signing
- [gotcha] Screen captures taken for checking appearance must be limited to the app's own window or panel rectangle and deleted afterwards, because wider captures include the user's other windows; the launch argument -AppleInterfaceStyle Dark does not switch the app to dark mode, so dark mode has to be checked by a person #appearance


- [fact] Since 2026-12-11 Tools/handtest.sh also runs Tools/WindowTest (library window: new entry, rename, autosave, undo, change on disk, save on close and on quit), launching the app with -OpenLibraryAtLaunch YES; a quit that reaches the app's save-on-quit code is sent with NSRunningApplication.terminate(), not kill
