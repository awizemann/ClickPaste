import AppKit

/// The design's amber for blanks (#8A4B00 on #FCEBD3), with a dark mode equivalent. Used wherever
/// entry text is shown with its blanks highlighted.
@MainActor
enum BlankHighlight {
    static let text = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0xF6 / 255, green: 0xC6 / 255, blue: 0x8B / 255, alpha: 1)
            : NSColor(srgbRed: 0x8A / 255, green: 0x4B / 255, blue: 0x00 / 255, alpha: 1)
    }

    static let background = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0x4D / 255, green: 0x32 / 255, blue: 0x16 / 255, alpha: 1)
            : NSColor(srgbRed: 0xFC / 255, green: 0xEB / 255, blue: 0xD3 / 255, alpha: 1)
    }
}
