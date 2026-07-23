import Combine
import Foundation

@MainActor
final class Preferences: ObservableObject {
    private enum Key {
        static let autoCollapseEnabled = "autoCollapseEnabled"
        static let autoCollapseDelay = "autoCollapseDelay"
        static let didArrangeControls = "didArrangeControls"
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

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.autoCollapseEnabled: true,
            Key.autoCollapseDelay: 8.0,
            Key.didArrangeControls: false,
        ])
        autoCollapseEnabled = defaults.bool(forKey: Key.autoCollapseEnabled)
        autoCollapseDelay = defaults.double(forKey: Key.autoCollapseDelay)
    }

    func resetLayoutMarker() {
        didArrangeControls = false
    }
}
