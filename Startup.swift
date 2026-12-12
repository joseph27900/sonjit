import Combine
import Foundation
import ServiceManagement

protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

final class Startup: ObservableObject {
    private let defaults: UserDefaults
    private let service: LoginService
    private static let rememberKey = "rememberShortcutMode"
    private static let activeKey = "lastShortcutModeActive"

    @Published private(set) var loginStatus: SMAppService.Status
    @Published private(set) var loginError: String?
    @Published private(set) var remembersMode: Bool

    init(defaults: UserDefaults = .standard, service: LoginService = SMAppService.mainApp) {
        self.defaults = defaults
        self.service = service
        loginStatus = service.status
        remembersMode = defaults.object(forKey: Self.rememberKey) as? Bool ?? true
    }

    var shouldRestore: Bool { remembersMode && defaults.bool(forKey: Self.activeKey) }

    func remember(_ enabled: Bool, active: Bool) {
        remembersMode = enabled
        defaults.set(enabled, forKey: Self.rememberKey)
        record(active: active)
    }

    // Called for explicit on/off actions, never for preview, application exit or a permission failure.
    func record(active: Bool) {
        defaults.set(remembersMode && active, forKey: Self.activeKey)
    }

    func refresh() {
        let status = service.status
        if status != loginStatus { loginStatus = status }
        if status == .enabled && loginError != nil { loginError = nil }
    }

    func setLogin(_ enabled: Bool) {
        loginError = nil
        refresh()
        guard enabled != (loginStatus == .enabled || loginStatus == .requiresApproval) else { return }
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            loginError = "로그인 항목을 변경할 수 없어요. " + error.localizedDescription
        }
        refresh()
    }
}

enum GestureMode {
    case off, preview, active

    var title: String {
        switch self {
        case .off: return "단축키 꺼짐"
        case .preview: return "인식 테스트 중"
        case .active: return "단축키 켜짐"
        }
    }
}

struct GestureSession {
    private(set) var mode: GestureMode = .off
    private(set) var resumeAfterPreview = false

    mutating func enter(_ newMode: GestureMode) {
        if mode == newMode { return }
        resumeAfterPreview = mode == .active && newMode == .preview
        mode = newMode
    }

    func afterPreview(permitted: Bool) -> GestureMode {
        resumeAfterPreview && permitted ? .active : .off
    }
}
