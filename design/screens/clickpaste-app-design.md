---
title: ClickPaste app design
type: note
permalink: clickpaste-design/screens/clickpaste-app-design
created: 2026-12-10
updated: 2026-12-10
tags:
- design
- screens
- accent
- canvas
---

The interface design for ClickPaste, a native macOS menu bar utility. The live, editable version is the Claude design canvas "ClickPaste app design": https://claude.ai/artifact/NXCjQBpFPJUs1kxi6dJ7Ts. A copy of its source is saved beside this note in `design/canvas/` (saved 2026-12-10); the canvas is the master, so re-copy after design changes. The `.dc.html` files only render inside the canvas (they load its `support.js`), but they are readable as plain HTML for exact sizes, spacing and wording.

## Screens

| File in design/canvas/ | Screen | What it shows |
|---|---|---|
| Main.dc.html | Library window | Three columns: folders (with counts and iCloud status), entries in the chosen folder, editor with menu title, text to insert, and the list of blanks found in the text |
| Settings.dc.html | Settings | Four groups: opening the menu (mouse trigger, keyboard shortcut), library (iCloud sync, location), inserting (restore clipboard, remember blank values), general (open at login, Accessibility permission status) |
| PointerMenu.dc.html | Menu at the pointer | Native menu: Recently Used on top, folders as submenus, then Open Library and Settings |
| FillIn.dc.html | Fill-in panel | Floating panel: live preview of what will be inserted, one field per blank, Cancel and Insert |
| Onboarding.dc.html | First run | Why the Accessibility permission is needed, what the app does not do, how to turn it on, waiting status |

## Rules for building from this design

- Colour: the app sets NO accent colour of its own. Selections, focus rings and main buttons use the Mac's system accent (in code: the default tint / `NSColor.controlAccentColor`; never a hardcoded colour and no custom AccentColor asset). The canvas shows Graphite (#6E6E73) only as a stand-in. Alan asked for this on 2026-12-10, replacing an earlier hardcoded blue.
- Look: plain native macOS controls and system font; light mode drawn, dark mode must follow the system automatically.
- Wording: variables are called "blanks" in the interface; the file syntax stays `{{name}}` and `{{name:default}}`. Blanks are highlighted in amber (#8A4B00 on #FCEBD3) wherever entry text is shown.
- Monospaced font for entry text and previews.
- Not yet designed: dark mode drawings, empty states (no entries, iCloud off), the hotkey recorder, error states (entry not downloaded yet, secure input blocking a paste).

## Observations
- [decision] The app uses the Mac's system accent colour everywhere and never a hardcoded or brand colour #accent
- [fact] Live design canvas is https://claude.ai/artifact/NXCjQBpFPJUs1kxi6dJ7Ts and its source copy is in design/canvas/ #canvas
- [convention] Variables are called blanks in the interface; file syntax stays {{name}} and {{name:default}} #wording
- [todo] Dark mode drawings, empty states, hotkey recorder and error states are not designed yet #gaps
