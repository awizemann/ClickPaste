/// A blank the user fills in before pasting: a name and an optional default value.
///
/// In entry text a blank is written `{{name}}` or `{{name:default}}`.
public struct Blank: Sendable, Hashable {
    /// The blank's name, without surrounding whitespace. Values are supplied by name.
    public let name: String

    /// The value used when none is supplied; empty when the blank has no default.
    public let defaultValue: String

    /// Creates a blank.
    public init(name: String, defaultValue: String = "") {
        self.name = name
        self.defaultValue = defaultValue
    }
}

/// Entry text parsed into literal text and blanks.
///
/// Parsing never fails: anything that is not a well-formed `{{name}}` or `{{name:default}}`
/// (an unclosed `{{name`, a lone `}}`, `{{}}`, names containing characters other than letters,
/// digits, underscore and spaces, single braces) stays literal text.
///
/// Ranges refer to ``source``, which the template keeps; use them only with that string.
public struct BlankTemplate: Sendable, Equatable {
    /// One blank written in the text.
    public struct Occurrence: Sendable, Equatable {
        /// The blank's name as written in this occurrence (whitespace trimmed).
        public let name: String
        /// The default written in this occurrence; empty if none.
        public let defaultValue: String
        /// The whole `{{...}}` in ``BlankTemplate/source``.
        public let range: Range<String.Index>
    }

    /// A run of the text: literal characters or one blank.
    public enum Segment: Sendable, Equatable {
        /// Literal text, as a range of ``BlankTemplate/source``.
        case text(Range<String.Index>)
        /// A blank occurrence.
        case blank(Occurrence)
    }

    /// The text that was parsed.
    public let source: String

    /// The text split into consecutive segments that together cover ``source`` exactly.
    /// Empty for empty text; never contains empty text segments.
    public let segments: [Segment]

    /// Parses `text`.
    public init(_ text: String) {
        source = text
        var segments: [Segment] = []
        let scalars = text.unicodeScalars
        var literalStart = scalars.startIndex
        var i = scalars.startIndex

        while i < scalars.endIndex {
            if let (occurrence, end) = Self.blank(at: i, in: text) {
                if literalStart < i { segments.append(.text(literalStart..<i)) }
                segments.append(.blank(occurrence))
                i = end
                literalStart = end
            } else {
                i = scalars.index(after: i)
            }
        }
        if literalStart < scalars.endIndex { segments.append(.text(literalStart..<scalars.endIndex)) }
        self.segments = segments
    }

    /// Every blank occurrence in order of appearance, repeats included.
    public var occurrences: [Occurrence] {
        segments.compactMap { if case .blank(let o) = $0 { o } else { nil } }
    }

    /// The distinct blanks in order of first appearance.
    ///
    /// A name that appears several times is one blank; its default is the first non-empty
    /// default given for that name anywhere in the text.
    public var blanks: [Blank] {
        var order: [String] = []
        var defaults: [String: String] = [:]
        for o in occurrences {
            if let existing = defaults[o.name] {
                if existing.isEmpty { defaults[o.name] = o.defaultValue }
            } else {
                order.append(o.name)
                defaults[o.name] = o.defaultValue
            }
        }
        return order.map { Blank(name: $0, defaultValue: defaults[$0] ?? "") }
    }

    /// The text with every blank replaced.
    ///
    /// Each occurrence becomes the value supplied for its name; with no value, the blank's
    /// resolved default (see ``blanks``); with no default, nothing. A supplied empty string is
    /// a real value and is used as is.
    /// - Parameter values: Replacement text keyed by blank name.
    public func rendered(with values: [String: String] = [:]) -> String {
        let resolved = Dictionary(blanks.map { ($0.name, $0.defaultValue) }, uniquingKeysWith: { first, _ in first })
        var result = ""
        for segment in segments {
            switch segment {
            case .text(let range):
                result += source[range]
            case .blank(let o):
                result += values[o.name] ?? resolved[o.name] ?? ""
            }
        }
        return result
    }

    // MARK: Scanning

    /// Parses a blank starting exactly at `start`; returns it and the index just past it.
    private static func blank(at start: String.Index, in text: String) -> (Occurrence, String.Index)? {
        let scalars = text.unicodeScalars
        guard scalars[start] == "{", let second = scalars.index(start, offsetBy: 1, limitedBy: scalars.endIndex),
              second < scalars.endIndex, scalars[second] == "{" else { return nil }

        let bodyStart = scalars.index(after: second)
        var bodyEnd = bodyStart
        while bodyEnd < scalars.endIndex, scalars[bodyEnd] != "}" { bodyEnd = scalars.index(after: bodyEnd) }
        guard bodyEnd < scalars.endIndex else { return nil }
        let close2 = scalars.index(after: bodyEnd)
        guard close2 < scalars.endIndex, scalars[close2] == "}" else { return nil }

        let body = scalars[bodyStart..<bodyEnd]
        let colon = body.firstIndex(of: ":")
        let rawName = body[bodyStart..<(colon ?? bodyEnd)]
        let name = trimmed(rawName)
        guard !name.isEmpty, name.allSatisfy(isNameScalar) else { return nil }

        let defaultValue = colon.map { String(body[body.index(after: $0)...]) } ?? ""
        let end = scalars.index(after: close2)
        return (Occurrence(name: String(name), defaultValue: defaultValue, range: start..<end), end)
    }

    private static func isNameScalar(_ s: Unicode.Scalar) -> Bool {
        if s == "_" || s == " " || Character(s).isLetter || s.properties.numericType == .decimal { return true }
        // Combining marks, so a decomposed accented letter ("e" + U+0301) counts as part of a name.
        switch s.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return false
        }
    }

    private static func trimmed(_ s: Substring.UnicodeScalarView) -> Substring.UnicodeScalarView {
        var s = s
        while let f = s.first, f == " " || f == "\t" { s = s.dropFirst() }
        while let l = s.last, l == " " || l == "\t" { s = s.dropLast() }
        return s
    }
}

public extension BlankTemplate.Occurrence {
    /// ``range`` as UTF-16 offsets into the template's source, for `NSRange`-based text views.
    func utf16Range(in template: BlankTemplate) -> Range<Int> {
        let u = template.source.utf16
        return u.distance(from: u.startIndex, to: range.lowerBound.samePosition(in: u) ?? u.startIndex)
            ..< u.distance(from: u.startIndex, to: range.upperBound.samePosition(in: u) ?? u.endIndex)
    }
}
