/// The modifier keys held during a mouse click, as plain values (no CGEvent/NSEvent).
public struct TriggerModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let option = TriggerModifiers(rawValue: 1 << 0)
    public static let command = TriggerModifiers(rawValue: 1 << 1)
    public static let control = TriggerModifiers(rawValue: 1 << 2)
    public static let shift = TriggerModifiers(rawValue: 1 << 3)

    /// Whether a right-click with these modifiers held opens the pointer menu (and is swallowed).
    ///
    /// Only Option on its own counts: Option combined with Command, Control or Shift is left to
    /// the app underneath, as is a plain right-click.
    public var opensPointerMenuOnRightClick: Bool {
        self == .option
    }
}
