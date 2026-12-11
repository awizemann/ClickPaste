import Testing
import ClickPasteCore

@Suite("Blanks")
struct BlanksTests {
    private func blanks(_ text: String) -> [Blank] { BlankTemplate(text).blanks }
    private func render(_ text: String, _ values: [String: String] = [:]) -> String {
        BlankTemplate(text).rendered(with: values)
    }

    @Test func findsBlanksWithAndWithoutDefaults() {
        #expect(blanks("ssh {{user}}@{{host:example.com}}") == [
            Blank(name: "user"),
            Blank(name: "host", defaultValue: "example.com"),
        ])
    }

    @Test func defaultMayBeEmptyOrContainPunctuation() {
        #expect(blanks("{{a:}}") == [Blank(name: "a", defaultValue: "")])
        #expect(blanks("{{p:/usr/local/bin: x.y {z}") == []) // single } then not }} -> malformed
        #expect(blanks("{{p:/usr/bin a.b:c}}") == [Blank(name: "p", defaultValue: "/usr/bin a.b:c")])
    }

    @Test func whitespaceAroundNameIsIgnored() {
        #expect(blanks("{{ user }}") == [Blank(name: "user")])
        #expect(blanks("{{  user  : x }}") == [Blank(name: "user", defaultValue: " x ")])
        #expect(render("{{ user }}", ["user": "bob"]) == "bob")
    }

    @Test func namesAllowLettersDigitsUnderscoreSpaces() {
        #expect(blanks("{{first name_2}}") == [Blank(name: "first name_2")])
        #expect(blanks("{{café}}") == [Blank(name: "café")])
        // Decomposed form ("e" + combining acute) is the same name as the precomposed one.
        #expect(blanks("{{cafe\u{301}}}") == [Blank(name: "café")])
        #expect(BlankTemplate("{{cafe\u{301}}}").rendered(with: ["café": "x"]) == "x")
    }

    @Test func repeatedNamesAreOneBlankInFirstAppearanceOrder() {
        #expect(blanks("{{b}} {{a}} {{b}} {{a}}").map(\.name) == ["b", "a"])
        #expect(BlankTemplate("{{b}} {{a}} {{b}}").occurrences.count == 3)
    }

    @Test func firstNonEmptyDefaultWinsInEitherOrder() {
        #expect(blanks("{{host}} {{host:example.com}}") == [Blank(name: "host", defaultValue: "example.com")])
        #expect(blanks("{{host:example.com}} {{host}}") == [Blank(name: "host", defaultValue: "example.com")])
        #expect(blanks("{{h:}} {{h:one}} {{h:two}}") == [Blank(name: "h", defaultValue: "one")])
        #expect(render("{{host}} … {{host:example.com}}") == "example.com … example.com")
    }

    @Test func suppliedValueBeatsDefault() {
        #expect(render("{{a:x}}-{{a}}", ["a": "v"]) == "v-v")
    }

    @Test func missingValueWithoutDefaultIsEmpty() {
        #expect(render("[{{a}}]") == "[]")
        #expect(render("[{{a:}}]") == "[]")
    }

    @Test func suppliedEmptyStringIsARealValue() {
        #expect(render("[{{a:dflt}}]", ["a": ""]) == "[]")
    }

    @Test func extraValuesAreIgnored() {
        #expect(render("x{{a}}", ["a": "1", "zzz": "2"]) == "x1")
    }

    @Test(arguments: [
        "{{name", "name}}", "{{}}", "{{ }}", "{{:x}}", "{{a-b}}", "{{a.b}}", "{{a\nb}}",
        "{name}", "{{name}", "}}{{", "{ {a}}", "{{a:b}c}}",
    ])
    func malformedInputStaysLiteral(_ text: String) {
        let template = BlankTemplate(text)
        #expect(template.occurrences.isEmpty, "\(text)")
        #expect(template.rendered() == text)
    }

    @Test func malformedNextToValidBlank() {
        #expect(render("{{x {{a:1}} }}", [:]) == "{{x 1 }}")
        #expect(render("{{{a}}}", ["a": "v"]) == "{v}")
        #expect(render("{{a{{b}}", ["b": "v"]) == "{{av")
        #expect(render("{{a}}}}", ["a": "v"]) == "v}}")
    }

    @Test func textWithoutBlanksIsUnchanged() {
        for text in ["", "plain", "  \n\t ", "a { b } c", "100% {done}"] {
            #expect(render(text) == text)
            #expect(BlankTemplate(text).blanks.isEmpty)
        }
    }

    @Test func nonASCIIAroundAndInsideDefaults() {
        let text = "👩‍👩‍👧 héllo {{ naïve : café ☕ 🎉 }} 日本語 {{b:日本}} 🙂"
        let t = BlankTemplate(text)
        #expect(t.blanks == [
            Blank(name: "naïve", defaultValue: " café ☕ 🎉 "),
            Blank(name: "b", defaultValue: "日本"),
        ])
        #expect(t.rendered() == "👩‍👩‍👧 héllo  café ☕ 🎉  日本語 日本 🙂")
        #expect(t.rendered(with: ["naïve": "ü", "b": "🙂🙂"]) == "👩‍👩‍👧 héllo ü 日本語 🙂🙂 🙂")
    }

    @Test func segmentsCoverSourceExactlyAndRangesMatchBlankText() {
        let text = "é{{a}}🙂 mid {{ b:ü }}{{a:x}} end 🎉"
        let t = BlankTemplate(text)
        var rebuilt = ""
        var previousEnd = text.startIndex
        for segment in t.segments {
            let range: Range<String.Index>
            switch segment {
            case .text(let r):
                #expect(!r.isEmpty)
                range = r
            case .blank(let o):
                range = o.range
                #expect(text[o.range].hasPrefix("{{") && text[o.range].hasSuffix("}}"))
            }
            #expect(range.lowerBound == previousEnd)
            previousEnd = range.upperBound
            rebuilt += text[range]
        }
        #expect(previousEnd == text.endIndex)
        #expect(rebuilt == text)
        #expect(t.occurrences.map { String(text[$0.range]) } == ["{{a}}", "{{ b:ü }}", "{{a:x}}"])
        #expect(t.occurrences.map(\.name) == ["a", "b", "a"])
    }

    @Test func utf16RangesMatchNSStringOffsets() {
        let text = "🙂é{{a}}🎉{{b:ü}}"
        let t = BlankTemplate(text)
        let ranges = t.occurrences.map { $0.utf16Range(in: t) }
        #expect(ranges == [3..<8, 10..<17])
        let units = Array(text.utf16)
        for (o, r) in zip(t.occurrences, ranges) {
            #expect(String(decoding: units[r], as: UTF16.self) == String(text[o.range]))
        }
    }

    @Test func emptyTextHasNoSegments() {
        #expect(BlankTemplate("").segments.isEmpty)
        #expect(BlankTemplate("{{a}}").segments.count == 1)
    }
}
