import Carbon
import Combine
import Foundation

struct AppGestureProfile: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    var bindings: [Gesture: Shortcut] = [:]
    var disabled: Set<Gesture> = []
    var paused = false
}

private struct GestureSettings: Codable {
    var global: [Gesture: Shortcut]
    var profiles: [AppGestureProfile]
}

// Decode exactly the format written by 0.5.0, including intentionally empty lists.
private struct LegacyProfile: Decodable {
    let id: String
    let name: String
    let bindings: [Gesture: Shortcut]
}

enum GestureRule: Equatable {
    case global(Shortcut?)
    case custom(Shortcut)
    case disabled
    case paused

    var shortcut: Shortcut? {
        switch self {
        case .global(let shortcut): return shortcut
        case .custom(let shortcut): return shortcut
        case .disabled, .paused: return nil
        }
    }
}

enum BindingChange {
    case assign(Shortcut)
    case remove
    case disable
    case resume
    case restoreDefault
}

final class GestureBindings: ObservableObject {
    static let factoryGlobal: [Gesture: Shortcut] = [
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

    private static let storageKey = "gestureSettings.v2"
    private static let legacyKey = "appGestureProfiles"
    private let defaults: UserDefaults
    @Published private var settings: GestureSettings
    let loadError: String?

    var profiles: [AppGestureProfile] { settings.profiles }
    var global: [Gesture: Shortcut] { settings.global }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        do {
            let loaded: GestureSettings
            if let value = defaults.object(forKey: Self.storageKey) {
                guard let data = value as? Data else { throw CocoaError(.fileReadCorruptFile) }
                loaded = try decoder.decode(GestureSettings.self, from: data)
            } else if let value = defaults.object(forKey: Self.legacyKey) {
                guard let data = value as? Data else { throw CocoaError(.fileReadCorruptFile) }
                let old = try decoder.decode([LegacyProfile].self, from: data)
                loaded = GestureSettings(global: Self.factoryGlobal, profiles: old.map {
                    AppGestureProfile(id: $0.id, name: $0.name, bindings: $0.bindings)
                })
            } else {
                loaded = GestureSettings(global: Self.factoryGlobal, profiles: Self.initialProfiles)
            }
            guard Set(loaded.profiles.map(\.id)).count == loaded.profiles.count,
                  loaded.profiles.allSatisfy({ !$0.id.isEmpty }) else { throw CocoaError(.fileReadCorruptFile) }
            settings = loaded
            loadError = nil
        } catch {
            // Never replace unreadable settings with new defaults or send a surprise shortcut.
            settings = GestureSettings(global: [:], profiles: [])
            loadError = "저장된 제스처를 읽지 못해 실행과 편집을 중단했어요. 기존 설정은 그대로 남아 있어요."
        }
    }

    func profile(_ id: String?) -> AppGestureProfile? {
        profiles.first { $0.id == id }
    }

    func rule(for gesture: Gesture, in bundleID: String?) -> GestureRule {
        if let app = profile(bundleID) {
            if app.paused { return .paused }
            if app.disabled.contains(gesture) { return .disabled }
            if let shortcut = app.bindings[gesture] { return .custom(shortcut) }
        }
        return .global(global[gesture])
    }

    func shortcut(for gesture: Gesture, in bundleID: String?) -> Shortcut? {
        rule(for: gesture, in: bundleID).shortcut
    }

    func add(_ profile: AppGestureProfile) -> Bool {
        guard !profile.id.isEmpty else { return false }
        if self.profile(profile.id) != nil { return true }
        var copy = settings
        copy.profiles.append(profile)
        return save(copy)
    }

    func remove(_ bundleID: String) -> Bool {
        guard let index = profiles.firstIndex(where: { $0.id == bundleID }) else { return false }
        var copy = settings
        copy.profiles.remove(at: index)
        return save(copy)
    }

    func setPaused(_ paused: Bool, in bundleID: String) -> Bool {
        guard let i = profiles.firstIndex(where: { $0.id == bundleID }) else { return false }
        var copy = settings
        copy.profiles[i].paused = paused
        return save(copy)
    }

    // nil scope means "all apps". Disabling an app rule retains its previous override.
    func change(_ change: BindingChange, for gesture: Gesture, in bundleID: String?) -> Bool {
        var copy = settings
        if let bundleID {
            guard let i = profiles.firstIndex(where: { $0.id == bundleID }) else { return false }
            switch change {
            case .assign(let shortcut):
                copy.profiles[i].bindings[gesture] = shortcut
                copy.profiles[i].disabled.remove(gesture)
            case .remove:
                copy.profiles[i].bindings.removeValue(forKey: gesture)
                copy.profiles[i].disabled.remove(gesture)
            case .disable: copy.profiles[i].disabled.insert(gesture)
            case .resume: copy.profiles[i].disabled.remove(gesture)
            case .restoreDefault: return false
            }
        } else {
            switch change {
            case .assign(let shortcut): copy.global[gesture] = shortcut
            case .remove: copy.global.removeValue(forKey: gesture)
            case .restoreDefault: copy.global[gesture] = Self.factoryGlobal[gesture]
            case .disable, .resume: return false
            }
        }
        return save(copy)
    }

    private func save(_ updated: GestureSettings) -> Bool {
        guard loadError == nil, let data = try? JSONEncoder().encode(updated) else { return false }
        defaults.set(data, forKey: Self.storageKey)
        settings = updated
        return true
    }
}
