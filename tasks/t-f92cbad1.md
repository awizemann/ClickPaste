---
id: t-f92cbad1
title: S1 Project scaffold (XcodeGen, Swift 6.4)
status: done
added: 2026-12-10
priority: urgent
---

## Description

Must land first, alone. Create the real project: XcodeGen spec (`project.yml`), app target that runs as a menu bar item with no Dock icon, local Swift package `Packages/ClickPasteCore` holding the shared entry and folder types, a test target with one real test, and signing config in `Config/` where the team and bundle identifier come from an untracked local file with a checked-in example (the project must still build and run without it). Swift 6.4 in Swift 6 language mode. README with the build steps. Owns: `project.yml`, `Config/`, `App/ClickPasteApp.swift`, `Packages/ClickPasteCore/Package.swift`, `Packages/ClickPasteCore/Sources/ClickPasteCore/Model/`, `README.md`, `.gitignore`. Done when `xcodegen generate` then an Xcode build and test both pass from a clean checkout, and the built app shows a menu bar item. Proves the new toolchain (Xcode 27, Swift 6.4, XcodeGen 2.46.0) works before other slices start. Plan: documents/plans/clickpaste-build-plan.md.

## Plan

Grounding plan (2026-12-10, Claude Personal account): builder sub-agent (Opus) creates project.yml, Config/, App/ClickPasteApp.swift, Packages/ClickPasteCore (model types + one real test), README.md, .gitignore additions. Test: xcodegen generate, then Xcode build and test from clean, then launch the built app and confirm the menu bar item appears. Audit: separate sub-agent given the files and these done-criteria only. Commit: only the files this slice created, staged by name.

## Artifacts

Committed on main as "Add project scaffold (S1)" (not pushed). Files: project.yml, Config/Base.xcconfig, Config/Local.example.xcconfig, App/ClickPasteApp.swift, Packages/ClickPasteCore (Package.swift, Model/Entry.swift, Model/Folder.swift, Tests/ModelTests.swift), README.md, .gitignore.
Tested 2026-12-10: regenerated from scratch, Xcode build and test pass (4 tests), app launched and its menu bar icon confirmed present while running and gone after quit. Independent audit (Sonnet): all 8 criteria met, no defects.
Notes for later slices: entry and folder identity is the path relative to the library root; do not set SWIFT_VERSION at target level in project.yml (it would override the xcconfig); local ad-hoc builds run without hardened runtime, and the Accessibility grant will only persist across rebuilds when signed with a team via Config/Local.xcconfig (matters for S4); the with-team signing path is untested.

