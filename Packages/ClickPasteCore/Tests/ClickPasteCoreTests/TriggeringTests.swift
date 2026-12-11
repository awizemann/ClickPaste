import Testing
import ClickPasteCore

@Suite("Triggering")
struct TriggeringTests {
    // MARK: Is this right-click ours?

    @Test("Option on its own opens the pointer menu")
    func optionOnlyIsOurs() {
        #expect(TriggerModifiers.option.opensPointerMenuOnRightClick)
    }

    @Test(
        "Any other modifier combination leaves the right-click alone",
        arguments: [
            [],
            [.option, .command],
            [.option, .shift],
            [.option, .control],
            [.option, .command, .control, .shift],
            [.command],
            [.control],
        ] as [TriggerModifiers]
    )
    func otherCombinationsAreNotOurs(modifiers: TriggerModifiers) {
        #expect(!modifiers.opensPointerMenuOnRightClick)
    }

    // MARK: May we paste?

    @Test("Same app in front and no secure input: paste")
    func sameAppPastes() {
        #expect(PasteDecision(targetApp: "com.example.editor", frontmostApp: "com.example.editor", secureInputEnabled: false, accessibilityGranted: true) == .paste)
    }

    @Test("A different app in front: refuse")
    func differentAppRefuses() {
        #expect(PasteDecision(targetApp: "com.example.editor", frontmostApp: "com.example.other", secureInputEnabled: false, accessibilityGranted: true) == .refuse(.frontmostAppChanged))
        #expect(PasteDecision(targetApp: "com.example.editor", frontmostApp: nil, secureInputEnabled: false, accessibilityGranted: true) == .refuse(.frontmostAppChanged))
    }

    @Test("Secure keyboard entry on: refuse")
    func secureInputRefuses() {
        #expect(PasteDecision(targetApp: "com.example.editor", frontmostApp: "com.example.editor", secureInputEnabled: true, accessibilityGranted: true) == .refuse(.secureInputEnabled))
    }

    @Test("Accessibility permission not granted: refuse before anything else")
    func noPermissionRefuses() {
        #expect(PasteDecision(targetApp: "com.example.editor", frontmostApp: "com.example.editor", secureInputEnabled: false, accessibilityGranted: false) == .refuse(.accessibilityNotGranted))
    }

    @Test("No app in front when the menu opened: refuse")
    func noTargetRefuses() {
        #expect(PasteDecision(targetApp: nil as String?, frontmostApp: "com.example.editor", secureInputEnabled: false, accessibilityGranted: true) == .refuse(.noTargetApp))
        #expect(PasteDecision(targetApp: nil as Int32?, frontmostApp: nil, secureInputEnabled: false, accessibilityGranted: true) == .refuse(.noTargetApp))
    }

    // MARK: Text to paste

    @Test(
        "Exactly one trailing line break is stripped; everything else is kept",
        arguments: [
            ("ls -la\n", "ls -la"),
            ("ls -la\r\n", "ls -la"),
            ("ls -la\n\n", "ls -la\n"),
            ("ls -la\r\n\r\n", "ls -la\r\n"),
            ("ls -la", "ls -la"),
            ("line one\nline two", "line one\nline two"),
            ("line one\r\nline two\n", "line one\r\nline two"),
            ("Hello {{name}}\n", "Hello {{name}}"),
            ("\n", ""),
            ("", ""),
        ]
    )
    func preparedText(body: String, expected: String) {
        #expect(PasteText.prepared(body) == expected)
    }
}
