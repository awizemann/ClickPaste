import Foundation

/// The last value inserted for each blank name, saved in user defaults.
@MainActor
final class BlankValuesStore {
    /// User default holding a dictionary from blank name to the last value inserted for it.
    static let defaultsKey = "LastBlankValues"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The last value inserted for the blank called `name`, if any.
    func lastValue(for name: String) -> String? {
        (defaults.dictionary(forKey: Self.defaultsKey) as? [String: String])?[name]
    }

    /// Remembers `values` (blank name to value) for the blanks called `names`. A name in `names`
    /// with no value (its field was left empty) is forgotten, so its default comes back next time.
    /// Values for other names are kept.
    func remember(_ values: [String: String], for names: [String]) {
        var all = defaults.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:]
        for name in names { all[name] = values[name] }
        defaults.set(all, forKey: Self.defaultsKey)
    }
}
