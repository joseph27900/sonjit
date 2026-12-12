import Combine
import Foundation

enum AppLanguage: String {
    case korean = "ko", english = "en"

    static func preferred(in languages: [String]) -> AppLanguage {
        for identifier in languages {
            let code = Locale.Language(identifier: identifier).languageCode?.identifier
            if let code, let match = AppLanguage(rawValue: code.lowercased()) { return match }
        }
        return .english
    }

    subscript(_ text: AppText) -> String {
        switch self {
        case .korean: return text.ko
        case .english: return text.en
        }
    }

    func shortcut(_ shortcut: Shortcut) -> String {
        // Old releases stored the fallback label inside the display string.
        guard shortcut.display.contains(" ") else { return shortcut.display }
        let suffix = " \(shortcut.key)"
        for prefix in ["키", "Key"] where shortcut.display.hasSuffix(prefix + suffix) {
            return String(shortcut.display.dropLast((prefix + suffix).count)) + self[.key] + suffix
        }
        return shortcut.display
    }
}

enum LanguageChoice: String, CaseIterable {
    case system, korean = "ko", english = "en"

    func title(in ui: AppLanguage) -> String {
        switch self {
        case .system: return ui[.system]
        case .korean: return "한국어"
        case .english: return "English"
        }
    }
}

// Shared by the dashboard and the menu bar. Never modify AppleLanguages or gesture data.
final class LanguageSettings: ObservableObject {
    private static let key = "interfaceLanguage"
    private let defaults: UserDefaults
    private let preferredLanguages: () -> [String]

    @Published private(set) var choice: LanguageChoice
    @Published private(set) var current: AppLanguage

    init(defaults: UserDefaults = .standard,
         preferredLanguages: @escaping () -> [String] = { Locale.preferredLanguages }) {
        self.defaults = defaults
        self.preferredLanguages = preferredLanguages
        let saved = LanguageChoice(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .system
        choice = saved
        current = AppLanguage(rawValue: saved.rawValue) ?? AppLanguage.preferred(in: preferredLanguages())
    }

    func select(_ value: LanguageChoice) {
        guard value != choice else { return }
        defaults.set(value.rawValue, forKey: Self.key)
        choice = value
        refresh()
    }

    func refresh() {
        let resolved = AppLanguage(rawValue: choice.rawValue) ?? AppLanguage.preferred(in: preferredLanguages())
        if current != resolved { current = resolved }
    }
}

// Store messages as pairs, including pending notices, so they update with the interface.
// Only the selected translation is passed to SwiftUI and AppKit.
struct AppText: Equatable {
    let ko: String
    let en: String

    init(_ ko: String, _ en: String) {
        self.ko = ko
        self.en = en
    }

    static func removeExplanation(_ app: String) -> AppText {
        AppText("\(app)의 제스처와 예외가 삭제되고 전역 설정이 적용돼요.",
                "Sonjit will remove the gestures and exceptions for \(app) and use your global settings.")
    }

    static func requestAccess(_ heading: AppText) -> AppText {
        AppText("macOS 안내가 뜨면 권한을 허용하세요. 안내가 없으면 설정 열기에서 ‘\(heading.ko)’ 항목을 확인하세요.",
                "Review the macOS prompt. If it doesn’t appear, click Open Settings and check \(heading.en).")
    }

    static func checkSettings(_ heading: AppText) -> AppText {
        AppText("개인정보 보호 및 보안에서 ‘\(heading.ko)’ 항목을 열고 손짓을 허용한 뒤 돌아오세요.",
                "Open \(heading.en) in Privacy & Security, review access for Sonjit, then return here.")
    }

    static func loginFailure(_ detail: String) -> AppText {
        AppText("로그인 항목을 변경할 수 없어요. \(detail)", "Couldn’t update the login item. \(detail)")
    }

    static func sent(_ shortcut: String) -> AppText {
        AppText("\(shortcut) 전송", "Sent \(shortcut)")
    }

    static func options(_ gesture: AppText) -> AppText {
        AppText("\(gesture.ko) 옵션", "Options for \(gesture.en)")
    }

    // Navigation and menus
    static let appName = AppText("손짓", "Sonjit")
    static let menuHint = AppText("손짓 · 트랙패드 제스처", "Sonjit · Trackpad gestures")
    static let openSonjit = AppText("손짓 열기", "Open Sonjit")
    static let quitSonjit = AppText("손짓 종료", "Quit Sonjit")
    static let quit = AppText("종료", "Quit")
    static let noRecent = AppText("최근 제스처 없음", "No recent gestures")
    static let startTest = AppText("인식 테스트 시작", "Start Gesture Test")
    static let turnOn = AppText("단축키 켜기", "Turn On Shortcuts")
    static let turnOff = AppText("끄기", "Turn Off")
    static let inactive = AppText("단축키 꺼짐", "Shortcuts off")
    static let testing = AppText("인식 테스트 중", "Testing gestures")
    static let active = AppText("단축키 켜짐", "Shortcuts on")
    static let gestures = AppText("제스처", "Gestures")
    static let allApps = AppText("모든 앱", "All Apps")
    static let addApp = AppText("앱 추가", "Add App")
    static let recent = AppText("최근 제스처", "Last gesture")
    static let test = AppText("인식 테스트", "Gesture Test")
    static let settings = AppText("설정", "Settings")
    static let language = AppText("언어", "Language")
    static let system = AppText("시스템 설정", "System")

    // Gestures and rules
    static let threeLeft = AppText("세 손가락 왼쪽", "Three-finger swipe left")
    static let threeRight = AppText("세 손가락 오른쪽", "Three-finger swipe right")
    static let threeDown = AppText("세 손가락 아래", "Three-finger swipe down")
    static let fourDown = AppText("네 손가락 아래", "Four-finger swipe down")
    static let topLeft = AppText("왼쪽 위 클릭", "Top-left click")
    static let topRight = AppText("오른쪽 위 클릭", "Top-right click")
    static let bottomLeft = AppText("왼쪽 아래 클릭", "Bottom-left click")
    static let bottomRight = AppText("오른쪽 아래 클릭", "Bottom-right click")
    static let swipes = AppText("스와이프", "Swipes")
    static let corners = AppText("모서리 클릭", "Corner clicks")
    static let preview = AppText("제스처 미리보기", "Gesture preview")
    static let globalShortcut = AppText("전역 단축키", "Global shortcut")
    static let globalSettings = AppText("전역 설정", "Global settings")
    static let appSettings = AppText("앱별 설정", "App settings")
    static let global = AppText("전역", "Global")
    static let custom = AppText("앱 전용", "Custom")
    static let paused = AppText("일시 정지", "Paused")
    static let appOff = AppText("이 앱에서 끔", "Off in this app")
    static let customOnly = AppText("이 앱에서만 사용", "Only in this app")
    static let noShortcut = AppText("단축키 미지정", "No shortcut assigned")
    static let useGlobal = AppText("전역 설정 사용", "Use Global Shortcut")
    static let appPaused = AppText("이 앱에서 손짓이 꺼져 있어요.", "Sonjit is paused in this app.")
    static let rulePaused = AppText("이 앱에서는 손짓이 꺼져 있어요.", "Paused in this app.")
    static let ruleDisabled = AppText("이 앱에서 끈 제스처예요.", "Disabled in this app.")
    static let unbound = AppText("지정한 단축키가 없어요.", "No shortcut assigned.")
    static let assign = AppText("지정", "Assign")
    static let assignShortcut = AppText("단축키 지정…", "Assign Shortcut…")
    static let editHint = AppText("클릭해 단축키 편집", "Click to edit this shortcut")
    static let rowHint = AppText("행을 클릭해 단축키를 편집하세요.", "Click a row to edit its shortcut.")

    // Apps
    static let chooseApp = AppText("제스처를 설정할 앱 선택", "Choose an app for gestures")
    static let add = AppText("추가", "Add")
    static let missingIdentifier = AppText("이 앱의 번들 식별자를 확인할 수 없어요.", "Couldn’t read this app’s bundle ID.")
    static let selfApp = AppText("손짓 자체에는 단축키를 보낼 수 없어요.", "Sonjit can’t send shortcuts to itself.")
    static let manageApp = AppText("앱 관리", "Manage app")
    static let removeApp = AppText("앱 제거…", "Remove App…")
    static let confirmRemoval = AppText("앱을 목록에서 제거할까요?", "Remove this app from the list?")
    static let remove = AppText("제거", "Remove")
    static let enableApp = AppText("이 앱에서 사용", "Use in this app")
    static let appHint = AppText("이 앱에서만 적용할 제스처를 선택하세요.", "Customize gestures for this app.")
    static let pausedHint = AppText("전역 단축키와 앱별 단축키가 모두 꺼져 있어요.", "All shortcuts are paused in this app.")
    static let enableGesture = AppText("이 앱에서 다시 켜기", "Enable in This App")
    static let disableGesture = AppText("이 앱에서 끄기", "Disable in This App")

    // Shortcut editor
    static let record = AppText("단축키를 누르세요", "Press a shortcut")
    static let stopRecording = AppText("Esc를 누르면 입력을 취소해요.", "Press Esc to cancel recording.")
    static let enterShortcut = AppText("단축키 입력", "Record Shortcut")
    static let recordHelp = AppText("클릭한 뒤 원하는 키 조합을 누르세요.", "Click here, then press the keys you want to use.")
    static let unassigned = AppText("미지정", "Unassigned")
    static let removeShortcut = AppText("단축키 삭제", "Remove Shortcut")
    static let restore = AppText("기본값 복원", "Restore Default")
    static let keepOverrides = AppText("앱에서 직접 지정하거나 꺼 둔 제스처는 유지돼요.", "App shortcuts and exceptions stay in place.")
    static let willQuit = AppText("실행 중인 앱을 종료하는 단축키예요.", "This shortcut quits the active app.")
    static let willClose = AppText("창이나 탭을 닫는 단축키예요.", "This shortcut closes the current window or tab.")
    static let saveFailure = AppText("설정을 저장할 수 없어요.", "Couldn’t save the settings.")
    static let cancel = AppText("취소", "Cancel")
    static let save = AppText("저장", "Save")
    static let key = AppText("키", "Key")

    // Gesture test
    static let endTest = AppText("테스트 종료", "End Test")
    static let waiting = AppText("제스처를 기다리는 중", "Waiting for a gesture")
    static let tryGesture = AppText("트랙패드를 쓸거나 모서리를 누르세요.", "Swipe or click a trackpad corner.")
    static let noDelivery = AppText("단축키를 보내지 않아요", "Shortcuts are paused during testing")
    static let resumeAfter = AppText("테스트를 끝내면 단축키가 다시 켜져요.", "Shortcuts will turn back on when you end the test.")
    static let stayOff = AppText("테스트를 끝내도 단축키는 꺼진 상태로 남아요.", "Shortcuts will stay off when you end the test.")
    static let tryCorner = AppText(
        "손가락 하나로 트랙패드 모서리를 눌러보세요. 일반 클릭은 그대로 전달돼요.",
        "Click a corner with one finger. Regular clicks still go through."
    )
    static let localCorner = AppText(
        "포인터를 손짓 창 위에 둔 다음 트랙패드 모서리를 한 손가락으로 눌러보세요.",
        "Move the pointer over Sonjit and click a trackpad corner with one finger."
    )
    static let checkApp = AppText("앱별 설정 확인", "Check app settings")
    static let tryApp = AppText(
        "다른 앱을 앞에 열고 제스처를 해보세요. 손짓에 돌아오면 적용된 설정을 볼 수 있어요.",
        "Try a gesture in another app. Return to Sonjit to see which rule applied."
    )
    static let shortcutSent = AppText("단축키를 보냈어요.", "Shortcut sent.")

    // Startup and permissions
    static let startup = AppText("시작 옵션", "Startup")
    static let login = AppText("로그인 시 손짓 실행", "Launch at login")
    static let loginHint = AppText("Mac에 로그인하면 손짓을 메뉴 막대에서 시작해요.", "Start Sonjit in the menu bar when you log in.")
    static let loginApproval = AppText(
        "로그인 항목에 등록됐어요. 시스템 설정에서 손짓을 허용해야 실행돼요.",
        "Allow Sonjit in System Settings to finish setting up launch at login."
    )
    static let loginNotFound = AppText(
        "로그인 항목을 찾을 수 없어요. 응용 프로그램 폴더에서 실행해 보세요.",
        "Login item missing. Try opening Sonjit from Applications."
    )
    static let loginItems = AppText("로그인 항목 열기", "Open Login Items")
    static let remember = AppText("단축키 상태 기억", "Remember shortcut state")
    static let rememberHint = AppText(
        "다음 실행 시 마지막으로 켜거나 끈 상태를 복원해요. 인식 테스트는 저장하지 않아요.",
        "Restore the last on or off setting at launch. Test mode is temporary."
    )
    static let permissions = AppText("권한", "Permissions")
    static let permissionSettings = AppText("권한 설정", "Permissions")
    static let refresh = AppText("상태 새로고침", "Refresh Status")
    static let accessHint = AppText(
        "앱별 예외는 손짓에서 단축키를 보낼지 정하는 설정이에요. macOS가 허용한 접근 범위는 시스템 설정에서 관리하세요.",
        "App exceptions control which shortcuts Sonjit sends. Manage macOS access in System Settings."
    )
    static let input = AppText("입력 모니터링", "Input Monitoring")
    static let shortcuts = AppText("단축키 실행", "Send Shortcuts")
    static let override = AppText("시스템 및 앱 보호 기능 오버라이드", "System & App Protection Override")
    static let accessibility = AppText("손쉬운 사용", "Accessibility")
    static let allowed = AppText("허용됨", "Allowed")
    static let optional = AppText("선택 사항", "Optional")
    static let required = AppText("설정 필요", "Setup required")
    static let inputHint = AppText(
        "다른 앱에서 모서리 클릭이 인식되지 않을 때 확인하세요.",
        "Check this if corner clicks don’t work in other apps."
    )
    static let shortcutHint = AppText(
        "사용 중인 앱에 단축키를 보내요. 시스템 보호 기능을 오버라이드하면 손짓이 Mac과 모든 앱을 제어하고 데이터에 접근할 수 있어요.",
        "Send shortcuts to the active app. Bypassing system protections gives Sonjit control of your Mac and apps and access to all your data."
    )
    static let request = AppText("권한 요청", "Request Permission")
    static let openSettings = AppText("설정 열기", "Open Settings")

    // Notices
    static let enableAccess = AppText("단축키를 보내려면 실행 권한을 허용하세요.", "Allow Sonjit to send shortcuts.")
    static let restoreAccess = AppText("단축키를 다시 사용하려면 실행 권한을 확인하세요.", "Check permissions to use shortcuts again.")
    static let lostAccess = AppText(
        "실행 권한이 없어 단축키를 껐어요. 설정에서 권한을 확인하세요.",
        "Shortcuts are off because access was lost. Check permissions in Settings."
    )
    static let trackpadFailed = AppText("내장 트랙패드를 시작할 수 없어요.", "Couldn’t connect to the built-in trackpad.")
    static let cornersFailed = AppText(
        "스와이프는 켜졌어요. 이 Mac에서 전역 모서리 클릭 제어를 시작할 수 없어요.",
        "Swipes are on. Global corner clicks couldn’t start on this Mac."
    )
    static let shortcutFailed = AppText(
        "단축키를 보내지 못했어요. 설정에서 단축키 실행 권한을 확인하세요.",
        "Couldn’t send the shortcut. Check Send Shortcuts in Settings."
    )
    static let saveChanges = AppText("변경 사항을 저장하지 못했어요.", "Couldn’t save your changes.")
    static let loadFailed = AppText(
        "저장된 제스처를 읽지 못해 실행과 편집을 중단했어요. 기존 설정은 그대로 남아 있어요.",
        "Couldn’t read your gestures. Shortcuts and editing are paused. Your settings are unchanged."
    )
}
