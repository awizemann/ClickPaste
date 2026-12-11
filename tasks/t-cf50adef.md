---
id: t-cf50adef
title: S2 Blanks: parse and fill in
status: done
added: 2026-12-10
priority: high
---

## Description

Pure logic in the core package, no interface. Find blanks written as `{{name}}` and `{{name:default}}` in entry text, list them once each in order of first appearance, and produce the final text from supplied values (falling back to defaults). Must behave sensibly for repeated names, a name with and without a default in the same entry, and malformed input such as unclosed braces (left as plain text). Reference behaviour: the `variables(in:)` and `render` functions in prototype/Sources/main.swift. Owns: `Packages/ClickPasteCore/Sources/ClickPasteCore/Blanks/` and its tests. Needs S1. Can run alongside S3 and S4. Done when tests cover the cases above and pass.

## Plan



## Artifacts

Committed on main as "Add blanks parsing and filling (S2)" (not pushed). Files: Packages/ClickPasteCore/Sources/ClickPasteCore/Blanks/BlankTemplate.swift, Tests/ClickPasteCoreTests/BlanksTests.swift.
Tested 2026-12-11: 21 tests pass in a clean build, in the worktree and again in the main checkout. Independent audit (Sonnet): all 8 criteria met; one minor defect found (a name typed with a separate combining accent was not recognised) and fixed with a test before commit.
API for later slices: BlankTemplate(text) never fails; .blanks (distinct, first-appearance order, first non-empty default wins); .occurrences and .segments with String.Index ranges into .source; Occurrence.utf16Range(in:) for NSRange highlighting; .rendered(with: [name: value]). Names are case-sensitive; default text is kept exactly as written.

