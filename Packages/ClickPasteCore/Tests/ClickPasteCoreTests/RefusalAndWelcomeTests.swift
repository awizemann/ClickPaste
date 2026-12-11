import Testing
import ClickPasteCore

@Suite("Refused-paste messages")
struct RefusalMessageTests {
    @Test("The brief's sentences, word for word")
    func exactSentences() {
        #expect(PasteDecision.Reason.accessibilityNotGranted.message == "ClickPaste needs the Accessibility permission to paste.")
        #expect(PasteDecision.Reason.frontmostAppChanged.message == "Not pasted: you switched apps.")
        #expect(PasteDecision.Reason.secureInputEnabled.message == "Not pasted: this field blocks pasting (secure input).")
        #expect(PasteDecision.Reason.noTargetApp.message == "Not pasted: no app was in front.")
    }

    @Test("Every reason has its own sentence, ending in a full stop")
    func distinctSentences() {
        let reasons: [PasteDecision.Reason] = [.accessibilityNotGranted, .noTargetApp, .frontmostAppChanged, .secureInputEnabled]
        let messages = reasons.map(\.message)
        #expect(Set(messages).count == reasons.count)
        #expect(messages.allSatisfy { $0.hasSuffix(".") })
    }

    @Test("A decision made by PasteDecision maps to the matching sentence")
    func decisionToSentence() {
        let decision = PasteDecision(targetApp: 1, frontmostApp: 2, secureInputEnabled: false, accessibilityGranted: true)
        guard case .refuse(let reason) = decision else {
            Issue.record("Expected a refusal, got \(decision)")
            return
        }
        #expect(reason.message == "Not pasted: you switched apps.")
    }
}

@Suite("Welcome at launch")
struct WelcomePolicyTests {
    @Test("Permission granted and welcome seen before: not shown")
    func notShownWhenAllDone() {
        #expect(!WelcomePolicy.showsAtLaunch(accessibilityGranted: true, hasSeenWelcome: true, forced: false))
    }

    @Test("Permission missing: shown, even if seen before")
    func shownWithoutPermission() {
        #expect(WelcomePolicy.showsAtLaunch(accessibilityGranted: false, hasSeenWelcome: true, forced: false))
        #expect(WelcomePolicy.showsAtLaunch(accessibilityGranted: false, hasSeenWelcome: false, forced: false))
    }

    @Test("First run: shown even with the permission granted")
    func shownOnFirstRun() {
        #expect(WelcomePolicy.showsAtLaunch(accessibilityGranted: true, hasSeenWelcome: false, forced: false))
    }

    @Test("Forced by the testing switch: always shown")
    func shownWhenForced() {
        #expect(WelcomePolicy.showsAtLaunch(accessibilityGranted: true, hasSeenWelcome: true, forced: true))
    }
}
