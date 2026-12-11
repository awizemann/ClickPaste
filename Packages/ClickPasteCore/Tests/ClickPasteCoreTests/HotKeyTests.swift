import Foundation
import Testing
import ClickPasteCore

@Suite("Hot key")
struct HotKeyTests {
    // MARK: Default

    @Test("The default is Control + Option + V")
    func defaultIsControlOptionV() {
        #expect(HotKey.default.keyCode == 9)
        #expect(HotKey.default.modifiers == [.control, .option])
        #expect(HotKey.default.isValid)
        #expect(HotKey.default.displayString(keyName: "V") == "⌃⌥V")
    }

    // MARK: Modifier symbols

    @Test("Modifier symbols come in the standard order whatever order they were added in")
    func symbolsInStandardOrder() {
        var modifiers: HotKeyModifiers = [.command]
        modifiers.insert(.shift)
        modifiers.insert(.option)
        modifiers.insert(.control)
        #expect(modifiers.symbols == "⌃⌥⇧⌘")
    }

    @Test(
        "Each modifier has its own symbol",
        arguments: [
            (HotKeyModifiers.control, "⌃"),
            (.option, "⌥"),
            (.shift, "⇧"),
            (.command, "⌘"),
            ([.shift, .command], "⇧⌘"),
            ([.control, .command], "⌃⌘"),
            ([], ""),
        ] as [(HotKeyModifiers, String)]
    )
    func symbols(modifiers: HotKeyModifiers, expected: String) {
        #expect(modifiers.symbols == expected)
    }

    @Test("The display string is the symbols followed by the key name")
    func displayString() {
        let hotKey = HotKey(keyCode: 49, modifiers: [.command, .shift])
        #expect(hotKey.displayString(keyName: "Space") == "⇧⌘Space")
    }

    // MARK: Validation

    @Test(
        "Control, Option or Command makes a usable shortcut",
        arguments: [
            [.control],
            [.option],
            [.command],
            [.shift, .command],
            [.control, .option, .shift, .command],
        ] as [HotKeyModifiers]
    )
    func acceptedModifiers(modifiers: HotKeyModifiers) {
        let hotKey = HotKey(keyCode: 0, modifiers: modifiers)
        #expect(hotKey.problem == nil)
        #expect(hotKey.isValid)
    }

    @Test("Shift alone or no modifier is rejected", arguments: [[], [.shift]] as [HotKeyModifiers])
    func rejectedModifiers(modifiers: HotKeyModifiers) {
        let hotKey = HotKey(keyCode: 0, modifiers: modifiers)
        #expect(hotKey.problem == .needsModifier)
        #expect(!hotKey.isValid)
    }

    @Test("A bare modifier key is rejected, even with modifiers held", arguments: Array(UInt16(54)...63))
    func modifierKeyRejected(keyCode: UInt16) {
        #expect(HotKey(keyCode: keyCode, modifiers: [.control, .option]).problem == .modifierKeyOnly)
    }

    @Test("Keys next to the modifier range are accepted", arguments: [UInt16(53), 64])
    func neighboursOfModifierRangeAccepted(keyCode: UInt16) {
        #expect(HotKey(keyCode: keyCode, modifiers: [.command]).isValid)
    }

    @Test("A key code outside the keyboard is rejected")
    func unknownKeyRejected() {
        #expect(HotKey(keyCode: 0x80, modifiers: [.command]).problem == .unsupportedKey)
        #expect(HotKey(keyCode: 0x7F, modifiers: [.command]).isValid)
    }

    @Test("Each problem has its own short message")
    func problemMessages() {
        let problems: [HotKey.Problem] = [.needsModifier, .modifierKeyOnly, .unsupportedKey]
        let messages = problems.map(\.message)
        #expect(Set(messages).count == problems.count)
        #expect(HotKey.Problem.needsModifier.message.contains("Control, Option or Command"))
        #expect(messages.allSatisfy { !$0.isEmpty && $0.count < 60 })
    }

    // MARK: Property list form

    @Test("A shortcut survives a round trip through its property-list form")
    func propertyListRoundTrip() {
        let hotKey = HotKey(keyCode: 40, modifiers: [.command, .shift])
        #expect(HotKey(propertyList: hotKey.propertyList) == hotKey)
        #expect(hotKey.propertyList == ["keyCode": 40, "modifiers": Int(HotKeyModifiers([.command, .shift]).rawValue)])
    }

    @Test("A shortcut survives a round trip through UserDefaults")
    func userDefaultsRoundTrip() throws {
        let suite = "HotKeyTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let hotKey = HotKey(keyCode: 1, modifiers: [.control, .command])
        defaults.set(hotKey.propertyList, forKey: "HotKey")
        #expect(HotKey(propertyList: defaults.object(forKey: "HotKey")) == hotKey)
    }

    @Test(
        "Missing or garbage values read back as the default",
        arguments: [
            nil,
            "⌃⌥V",
            42,
            [1, 2],
            [String: Int](),
            ["keyCode": 1],
            ["modifiers": 1],
            ["keyCode": "1", "modifiers": "1"] as [String: any Sendable],
            ["keyCode": true, "modifiers": 1] as [String: any Sendable],
            ["keyCode": -1, "modifiers": 1],
            ["keyCode": 500, "modifiers": 1],
            ["keyCode": 1, "modifiers": 255],
            ["keyCode": 1, "modifiers": -3],
            ["keyCode": 1.5, "modifiers": 1] as [String: any Sendable],
            ["keyCode": 1, "modifiers": 0],
            ["keyCode": 1, "modifiers": 4],
            ["keyCode": 56, "modifiers": 3],
        ] as [(any Sendable)?]
    )
    func garbageReadsAsDefault(value: (any Sendable)?) {
        #expect(HotKey(propertyList: value) == .default)
    }

    @Test("Codable round trip keeps the shortcut")
    func codableRoundTrip() throws {
        let hotKey = HotKey(keyCode: 12, modifiers: [.option, .command])
        let data = try JSONEncoder().encode(hotKey)
        #expect(try JSONDecoder().decode(HotKey.self, from: data) == hotKey)
    }
}
