import Combine
import Foundation

@MainActor
final class Preferences: ObservableObject {
    private enum Key {
        static let autoCollapseEnabled = "autoCollapseEnabled"
        static let autoCollapseDelay = "autoCollapseDelay"
        static let didArrangeControls = "didArrangeControls"
        static let didSeedMenuBarVisibility = "didSeedMenuBarVisibility"
        static let menuBarVisibility = "menuBarVisibility"
    }

    private let defaults: UserDefaults

    @Published var autoCollapseEnabled: Bool {
        didSet { defaults.set(autoCollapseEnabled, forKey: Key.autoCollapseEnabled) }
    }

    @Published var autoCollapseDelay: Double {
        didSet { defaults.set(autoCollapseDelay, forKey: Key.autoCollapseDelay) }
    }

    var didArrangeControls: Bool {
        get { defaults.bool(forKey: Key.didArrangeControls) }
        set { defaults.set(newValue, forKey: Key.didArrangeControls) }
    }

    var didSeedMenuBarVisibility: Bool {
        defaults.bool(forKey: Key.didSeedMenuBarVisibility)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.autoCollapseEnabled: true,
            Key.autoCollapseDelay: 8.0,
            Key.didArrangeControls: false,
            Key.didSeedMenuBarVisibility: false,
        ])
        autoCollapseEnabled = defaults.bool(forKey: Key.autoCollapseEnabled)
        autoCollapseDelay = defaults.double(forKey: Key.autoCollapseDelay)
    }

    func resetLayoutMarker() {
        didArrangeControls = false
    }

    func desiredVisibility(for stableIdentifier: String) -> Bool? {
        visibilityPreferences[stableIdentifier]
    }

    @discardableResult
    func setDesiredVisibilityIfMissing(
        _ isVisible: Bool,
        for stableIdentifier: String
    ) -> Bool {
        var preferences = visibilityPreferences
        guard preferences[stableIdentifier] == nil else { return false }
        preferences[stableIdentifier] = isVisible
        defaults.set(preferences, forKey: Key.menuBarVisibility)
        return true
    }

    func setDesiredVisibility(_ isVisible: Bool, for stableIdentifier: String) {
        var preferences = visibilityPreferences
        preferences[stableIdentifier] = isVisible
        defaults.set(preferences, forKey: Key.menuBarVisibility)
    }

    @discardableResult
    func seedMenuBarVisibilityIfNeeded(_ baseline: [String: Bool]) -> Bool {
        guard !didSeedMenuBarVisibility else { return false }
        var preferences = visibilityPreferences
        for (stableIdentifier, isVisible) in baseline
            where preferences[stableIdentifier] == nil {
            preferences[stableIdentifier] = isVisible
        }
        defaults.set(preferences, forKey: Key.menuBarVisibility)
        defaults.set(true, forKey: Key.didSeedMenuBarVisibility)
        return true
    }

    var allDesiredVisibility: [String: Bool] {
        visibilityPreferences
    }

    private var visibilityPreferences: [String: Bool] {
        guard let dictionary = defaults.dictionary(forKey: Key.menuBarVisibility) else {
            return [:]
        }
        return dictionary.reduce(into: [:]) { result, entry in
            if let value = entry.value as? Bool {
                result[entry.key] = value
            } else if let number = entry.value as? NSNumber {
                result[entry.key] = number.boolValue
            }
        }
    }
}
