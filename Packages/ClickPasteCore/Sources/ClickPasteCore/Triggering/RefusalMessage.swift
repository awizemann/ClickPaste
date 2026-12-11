extension PasteDecision.Reason {
    /// One short, plain sentence telling the user why nothing was pasted, shown near the pointer.
    public var message: String {
        switch self {
        case .accessibilityNotGranted:
            "ClickPaste needs the Accessibility permission to paste."
        case .noTargetApp:
            "Not pasted: no app was in front."
        case .frontmostAppChanged:
            "Not pasted: you switched apps."
        case .secureInputEnabled:
            "Not pasted: this field blocks pasting (secure input)."
        }
    }
}
