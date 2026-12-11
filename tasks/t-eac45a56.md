---
id: t-eac45a56
title: S5 Fill-in panel and real library in the menu
status: done
added: 2026-12-10
priority: high
---

## Description

Join the pieces. The fill-in panel from the design (design/canvas/FillIn.dc.html): floats over the app in front without taking it out of focus, one field per blank, live preview of what will be inserted, Return inserts, Esc cancels, last-used values remembered across launches. It uses S2 for blanks. The pointer menu now shows the real library from S3 (a local folder for now) instead of sample data, including a Recently Used section. Then retire the prototype: remove `prototype/` and its log file once the real app does everything it did. Owns: `App/FillIn/`, small edits in `App/Menu/`. Needs S2, S3, S4. Done when Alan can quit the prototype, run the real app, edit a text file in the library folder and see the menu change, and fill in and paste a command with blanks in a terminal. This completes the session goal.

## Plan



## Artifacts

Committed on main as "Add fill-in panel and real library in the menu (S5)" (not pushed). Files: App/Library/ (LibraryLocation, LibraryModel, StarterLibrary, RecentsStore), App/FillIn/ (FillInPanel, FillInController, BlankValuesStore), core Recents/RecentEntries.swift + RecentsTests.swift, edits to AppDelegate, PointerMenuPresenter, ClickPasteApp, README; SampleLibrary.swift deleted.
Tested 2026-12-11 on Alan's Mac: 50 unit tests pass; a scripted test driving a scratch TextEdit document passes all 15 checks (entry from the library folder pastes; Recently Used offers the last entry first; fill-in panel appears with TextEdit still in front and typing goes to the panel; typed value plus default is pasted; clipboard restored; last value remembered; Tab reaches the second field; Esc pastes nothing; triggering the menu closes an open panel and focus returns to TextEdit; a file added on disk appears in the menu without restart; plain right-click still reaches TextEdit). Menu and panel appearance checked from screen captures and match the design (light mode). First-run seeding verified by the builder on a scratch folder (7 starter files; not re-seeded on second launch; an existing empty folder left alone).
Independent audit (Opus): all 16 criteria met, no serious or moderate defects. Fixed before commit: clearing a field now forgets the remembered value for that blank; README no longer says the hotkey needs the permission. Left open, minor: seeding could add starter files into a folder that some other process creates in the instant between the existence check and the create (nothing is overwritten); revisit in S6 when the folder moves to iCloud.
Not yet done from this task: the prototype is NOT removed. It was never committed, so deleting it is permanent; it stays until Alan has tried the real app himself. Still untested: dark mode look, browser/terminal/Electron targets with the real app, the not-trusted permission flow, and the app launched normally as a team-signed app (tests launched the binary from a shell, which inherits Accessibility trust).
UserDefaults keys: LibraryPath (override, used by tests), RecentEntryIDs, LastBlankValues. Default library folder: ~/Library/Application Support/ClickPaste/Library.

