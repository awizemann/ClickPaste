/// Turns the final text of an entry into exactly what is pasted.
public enum PasteText {
    /// The text to paste for `text`: unchanged, except that ONE trailing line break (`\n` or
    /// `\r\n`) is removed, so a pasted shell command does not run by itself.
    public static func prepared(_ text: String) -> String {
        // In Swift, "\r\n" is a single Character, so `last` sees it as one line break.
        guard let last = text.last, last == "\n" || last == "\r\n" else {
            return text
        }
        return String(text.dropLast())
    }
}
