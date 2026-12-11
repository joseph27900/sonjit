import Carbon
import Combine
import Foundation

struct AppGestureProfile: Identifiable, Codable {
    let id: String  // macOS bundle identifier
    let name: String
    var bindings: [Gesture: Shortcut] = [:]
}

final class GestureBindings: ObservableObject {
    static let global: [Gesture: Shortcut] = [
        .threeDown: Shortcut(key: CGKeyCode(kVK_ANSI_W), flags: .maskCommand, keyLabel: "W"),
        .fourDown: Shortcut(key: CGKeyCode(kVK_ANSI_M), flags: .maskCommand, keyLabel: "M"),
        .corner(.topLeft): Shortcut(key: CGKeyCode(kVK_ANSI_Q), flags: .maskCommand, keyLabel: "Q"),
        .corner(.topRight): Shortcut(key: CGKeyCode(kVK_ANSI_5), flags: [.maskCommand, .maskShift], keyLabel: "5"),
    ]

    private static let browserDefaults: [Gesture: Shortcut] = [
        .threeLeft: Shortcut(key: CGKeyCode(kVK_RightArrow), flags: [.maskCommand, .maskAlternate], keyLabel: "→"),
        .threeRight: Shortcut(key: CGKeyCode(kVK_LeftArrow), flags: [.maskCommand, .maskAlternate], keyLabel: "←"),
        .corner(.bottomLeft): Shortcut(key: CGKeyCode(kVK_ANSI_T), flags: .maskCommand, keyLabel: "T"),
    ]
    private static let initialProfiles = [
        AppGestureProfile(id: "com.brave.Browser", name: "Brave", bindings: browserDefaults),
        AppGestureProfile(id: "ai.perplexity.comet", name: "Comet", bindings: browserDefaults),
    ]
    private static let storageKey = "appGestureProfiles"

    @Published private(set) var profiles: [AppGestureProfile]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.storageKey).flatMap {
            try? JSONDecoder().decode([AppGestureProfile].self, from: $0)
        }
        profiles = saved ?? Self.initialProfiles
    }

    func shortcut(for gesture: Gesture, in bundleID: String?) -> Shortcut? {
        let appShortcut = profiles.first(where: { $0.id == bundleID })?.bindings[gesture]
        return appShortcut ?? Self.global[gesture]
    }

    @discardableResult
    func add(_ profile: AppGestureProfile) -> Bool {
        if profiles.contains(where: { $0.id == profile.id }) { return true }
        return save(profiles + [profile])
    }

    @discardableResult
    func set(_ shortcut: Shortcut?, for gesture: Gesture, in bundleID: String) -> Bool {
        guard let index = profiles.firstIndex(where: { $0.id == bundleID }) else { return false }
        var updated = profiles
        updated[index].bindings[gesture] = shortcut
        return save(updated)
    }

    @discardableResult
    func remove(_ bundleID: String) -> Bool {
        save(profiles.filter { $0.id != bundleID })
    }

    private func save(_ updated: [AppGestureProfile]) -> Bool {
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        defaults.set(data, forKey: Self.storageKey)
        profiles = updated
        return true
    }
}
