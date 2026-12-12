import AppKit
import SwiftUI
import ServiceManagement

enum GesturePermission: Equatable {
    case inputMonitoring, postEvents

    var title: String {
        switch self {
        case .inputMonitoring: return "입력 모니터링"
        case .postEvents: return "단축키 실행"
        }
    }

    var symbol: String {
        switch self {
        case .inputMonitoring: return "hand.tap"
        case .postEvents: return "command"
        }
    }

    var settingsHeading: String {
        switch self {
        case .inputMonitoring:
            return "입력 모니터링"
        case .postEvents:
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return version.majorVersion > 27 || version.minorVersion >= 3 ? "시스템 및 앱 보호 기능 오버라이드" : "손쉬운 사용"
        }
    }

    var settingsURL: URL? {
        let root = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        return URL(string: self == .inputMonitoring ? root + "?Privacy_ListenEvent" : root)
    }
}

enum DashboardPage: Hashable {
    case all, app(String), test, settings

    var appID: String? {
        if case .app(let id) = self { return id }
        return nil
    }
}

struct GestureDetection: Equatable {
    let gesture: Gesture
    let rule: GestureRule
    let app: String?
    let sent: Bool

    var detail: String {
        if sent { return "단축키를 보냈어요." }
        switch rule {
        case .paused: return "이 앱에서는 손짓이 꺼져 있어요."
        case .disabled: return "이 앱에서 끈 제스처예요."
        case .global(nil): return "지정한 단축키가 없어요."
        case .global: return "전역 설정"
        case .custom: return "앱별 설정"
        }
    }
}

final class DashboardState: ObservableObject {
    @Published var session = GestureSession()
    var mode: GestureMode { session.mode }
    @Published var page = DashboardPage.all
    var beforeTest = DashboardPage.all
    @Published var inputGranted = false
    @Published var postGranted = false
    @Published var cornerMonitorReady = false
    @Published var detection: GestureDetection?
    @Published var notice: String?
}

// A gesture or hover update should not ask Launch Services for every icon again.
private struct ProfileIcon: View, Equatable {
    let bundleID: String

    var body: some View {
        Group {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "app").font(.system(size: 15, weight: .medium))
            }
        }
        .frame(width: 20, height: 20)
    }
}

struct Dashboard: View {
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.6.1"
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var state: DashboardState
    @ObservedObject var bindings: GestureBindings
    @ObservedObject var startup: Startup
    var icon: NSImage? = Bundle.main.image(forResource: NSImage.Name("AppIcon"))
    let startPreview: () -> Void
    let endPreview: () -> Void
    let enable: () -> Void
    let disable: () -> Void
    let requestPermission: (GesturePermission) -> Void
    let openSettings: (GesturePermission) -> Void
    let refreshPermissions: () -> Void

    @State private var target: EditingTarget?
    @State private var pendingRemoval: AppGestureProfile?
    @State private var highlighted: Gesture = .threeDown
    @State private var hover: Gesture?
    @State private var saveError: String?

    private var theme: SonjitTheme { SonjitTheme(scheme: scheme) }
    private var profile: AppGestureProfile? { bindings.profile(state.page.appID) }
    private var title: String {
        switch state.page {
        case .all: return "모든 앱"
        case .app: return profile?.name ?? "앱별 설정"
        case .test: return "인식 테스트"
        case .settings: return "설정"
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 205).background(theme.sidebar)
            Rectangle().fill(theme.edge).background(theme.sidebar).frame(width: 1)
            VStack(spacing: 0) {
                header.padding(.horizontal, 26).padding(.vertical, 18)
                ScrollView {
                    VStack(alignment: .leading, spacing: 17) {
                        if let message = bindings.loadError ?? saveError ?? state.notice {
                            notice(message, settings: !state.postGranted && state.page != .settings)
                        } else if !state.postGranted && state.page != .test && state.page != .settings {
                            notice("단축키를 보내려면 실행 권한을 허용하세요.", settings: true)
                        }
                        switch state.page {
                        case .test: testPage
                        case .settings: settingsPage
                        case .all, .app: bindingsPage
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 920)
                    .frame(maxWidth: .infinity)
                }
                .id(state.page)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.canvas)
        }
        .frame(minWidth: 744, minHeight: 498)
        .tint(theme.accent)
        .onChange(of: state.page) { _, newPage in
            hover = nil
            saveError = nil
            highlighted = Gesture.available.first { bindings.profile(newPage.appID)?.bindings[$0] != nil } ?? .threeDown
        }
        .sheet(item: $target) { item in
            ShortcutEditor(bindings: bindings, target: item).tint(theme.accent)
        }
        .alert("앱을 목록에서 제거할까요?", isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { app in
            Button("제거", role: .destructive) {
                if bindings.remove(app.id) { select(.all) } else { showSaveError() }
            }
            Button("취소", role: .cancel) {}
        } message: { app in
            Text("\(app.name)의 제스처와 예외가 삭제되고 전역 설정이 적용돼요.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if let icon {
                    Image(nsImage: icon).resizable().interpolation(.high).frame(width: 39, height: 39)
                }
                Text("손짓").font(.system(size: 23, weight: .bold))
                Spacer()
                Text(Self.version).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8).padding(.top, 17).padding(.bottom, 27)
            sectionLabel("제스처").padding(.leading, 10).padding(.bottom, 7)
            navButton(.all, title: "모든 앱", symbol: "square.grid.2x2.fill")
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(bindings.profiles) { app in
                        navButton(.app(app.id), title: app.name, symbol: "app", app: app)
                    }
                    Button(action: addApp) {
                        HStack(spacing: 10) {
                            Image(systemName: "plus").frame(width: 20)
                            Text("앱 추가").fontWeight(.medium)
                            Spacer()
                        }
                        .padding(.horizontal, 11).frame(height: 35).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.accent)
                    .disabled(bindings.loadError != nil)
                }
                .padding(.vertical, 3)
            }
            if let detection = state.detection, state.mode == .active {
                VStack(alignment: .leading, spacing: 6) {
                    Text("최근 제스처").foregroundStyle(.secondary).font(.caption)
                    Text(detection.gesture.label).font(.callout.weight(.medium))
                    Text(detection.sent ? (detection.rule.shortcut?.display ?? "") + " 전송" : detection.detail)
                        .foregroundStyle(.secondary).font(.caption).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(11)
                .background(theme.edge.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }
            Divider().padding(.horizontal, 6).padding(.vertical, 12)
            navButton(.test, title: "인식 테스트", symbol: "hand.tap")
            navButton(.settings, title: "설정", symbol: "gearshape")
                .padding(.top, 3).padding(.bottom, 16)
        }
        .padding(.horizontal, 12)
    }

    private func navButton(_ page: DashboardPage, title: String, symbol: String,
                           app: AppGestureProfile? = nil) -> some View {
        let selected = state.page == page
        return Button { select(page) } label: {
            HStack(spacing: 10) {
                if let app {
                    ProfileIcon(bundleID: app.id).equatable()
                } else {
                    Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 20)
                }
                Text(title).font(.system(size: 14, weight: selected ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
                if app?.paused == true {
                    Image(systemName: "pause.circle").accessibilityLabel("일시 정지")
                }
                if page == .settings && !state.postGranted {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 11).frame(height: 37)
            .foregroundStyle(selected ? theme.accent : Color.primary)
            .background(selected ? theme.selected : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title)
    }

    private func select(_ page: DashboardPage) {
        if page == .test { startPreview(); return }
        if state.page == .test { endPreview() }
        state.page = page
    }

    private func addApp() {
        do {
            guard let app = try AppPicker.choose() else { return }
            guard bindings.add(app) else { showSaveError(); return }
            select(.app(app.id))
        } catch { saveError = error.localizedDescription }
    }

    private func showSaveError() { saveError = "변경 사항을 저장하지 못했어요." }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 24, weight: .bold)).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            if let app = profile {
                Menu {
                    Button("앱 제거…", role: .destructive) { pendingRemoval = app }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("앱 관리")
            }
            Spacer(minLength: 6)
            if state.page == .test {
                Button("테스트 종료", action: endPreview).buttonStyle(.bordered)
            } else {
                Toggle(isOn: Binding(get: { state.mode == .active }, set: { $0 ? enable() : disable() })) {
                    Text(state.mode.title).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(state.mode == .active ? theme.accent : Color.secondary)
                }
                .toggleStyle(.switch).controlSize(.small).fixedSize()
                .disabled(bindings.loadError != nil)
            }
        }
    }

    private func notice(_ text: String, settings: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if settings { Button("권한 설정") { select(.settings) }.controlSize(.small) }
        }
        .padding(12).background(Color.orange.opacity(0.095), in: RoundedRectangle(cornerRadius: 11))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(theme.edge))
    }

    @ViewBuilder private var bindingsPage: some View {
        let focus = hover ?? highlighted
        let rule = bindings.rule(for: focus, in: state.page.appID)
        let paused = profile?.paused == true
        GestureBanner(overline: "제스처 미리보기", gesture: focus, caption: sourceLabel(rule),
                      shortcut: rule.shortcut?.display)
        if let app = profile {
            HStack {
                Text(paused ? "전역 단축키와 앱별 단축키가 모두 꺼져 있어요." : "이 앱에서만 적용할 제스처를 선택하세요.")
                    .foregroundStyle(.secondary).font(.callout)
                Spacer()
                Toggle("이 앱에서 사용", isOn: Binding(get: { !app.paused }, set: { enabled in
                    if !bindings.setPaused(!enabled, in: app.id) { showSaveError() }
                }))
                .toggleStyle(.switch).fixedSize().controlSize(.small)
            }
        }
        gestureGroup("스와이프", gestures: Gesture.swipes, showHint: true)
            .disabled(paused || bindings.loadError != nil)
        gestureGroup("모서리 클릭", gestures: Corner.allCases.map(Gesture.corner))
            .disabled(paused || bindings.loadError != nil)
    }

    private func sourceLabel(_ rule: GestureRule) -> String {
        switch rule {
        case .global(nil): return "단축키 미지정"
        case .global: return profile == nil ? "전역 단축키" : "전역 설정 사용"
        case .custom: return "이 앱에서만 사용"
        case .disabled: return "이 앱에서 끔"
        case .paused: return "이 앱에서 손짓이 꺼져 있어요."
        }
    }

    private func gestureGroup(_ title: String, gestures: [Gesture], showHint: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                sectionLabel(title)
                Spacer()
                if showHint {
                    Text("행을 클릭해 단축키를 편집하세요.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 3)
            card {
                ForEach(gestures, id: \.self) { gesture in
                    if gesture != gestures.first { Divider().padding(.leading, 51) }
                    gestureRow(gesture)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
    }

    private func gestureRow(_ gesture: Gesture) -> some View {
        let appID = state.page.appID
        let rule = bindings.rule(for: gesture, in: appID)
        let focused = (hover ?? highlighted) == gesture
        let edit = {
            highlighted = gesture
            target = EditingTarget(gesture: gesture, appID: appID)
        }
        return HStack(spacing: 0) {
            Button(action: edit) {
                HStack(spacing: 12) {
                    GestureGlyph(gesture: gesture).foregroundStyle(focused ? theme.accent : Color.secondary)
                    Text(gesture.label).font(.system(size: 14, weight: .medium))
                    Spacer(minLength: 4)
                    if case .global = rule, appID != nil {
                        Text("전역").font(.caption).foregroundStyle(.secondary)
                    } else if case .custom = rule {
                        Text("앱 전용").font(.caption.weight(.medium)).foregroundStyle(theme.accent)
                    }
                    if let shortcut = rule.shortcut {
                        Keycap(text: shortcut.display)
                    } else if rule == .paused || rule == .disabled {
                        Text(rule == .paused ? "일시 정지" : "이 앱에서 끔")
                            .font(.callout).foregroundStyle(.secondary)
                    } else {
                        Label("지정", systemImage: "plus").font(.callout.weight(.medium)).foregroundStyle(theme.accent)
                    }
                }
                .padding(.leading, 16).padding(.trailing, 10).frame(height: 43)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("클릭해 단축키 편집")
            Menu {
                Button("단축키 지정…", action: edit)
                if let app = profile {
                    Button("전역 설정 사용") { apply(.remove, to: gesture) }
                        .disabled(app.bindings[gesture] == nil && !app.disabled.contains(gesture))
                    if app.disabled.contains(gesture) {
                        Button("이 앱에서 다시 켜기") { apply(.resume, to: gesture) }
                    } else {
                        Button("이 앱에서 끄기") { apply(.disable, to: gesture) }
                    }
                } else {
                    if let original = GestureBindings.factoryGlobal[gesture] {
                        Button("기본값 복원  ·  \(original.display)") { apply(.restoreDefault, to: gesture) }
                            .disabled(original == rule.shortcut)
                    }
                    Button("단축키 삭제", role: .destructive) { apply(.remove, to: gesture) }
                        .disabled(rule.shortcut == nil)
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 22, height: 26).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.trailing, 12)
            .accessibilityLabel("\(gesture.label) 옵션")
        }
        .background(focused ? theme.selected.opacity(0.65) : Color.clear)
        .onHover { inside in
            if inside { hover = gesture } else if hover == gesture { hover = nil }
        }
    }

    private func apply(_ change: BindingChange, to gesture: Gesture) {
        highlighted = gesture
        if !bindings.change(change, for: gesture, in: state.page.appID) { showSaveError() }
    }

    @ViewBuilder private var testPage: some View {
        let last = state.detection
        GestureBanner(overline: last?.app ?? "인식 테스트", gesture: last?.gesture,
                      caption: last?.detail ?? "트랙패드를 쓸거나 모서리를 누르세요.",
                      shortcut: last?.rule.shortcut?.display, large: true)
        if state.mode != .preview {
            Button("인식 테스트 시작", action: startPreview)
        } else {
            card {
                infoRow("hand.tap", title: "단축키를 보내지 않아요",
                        detail: state.session.resumeAfterPreview ? "테스트를 끝내면 단축키가 다시 켜져요." : "테스트를 끝내도 단축키는 꺼진 상태로 남아요.")
                Divider().padding(.leading, 52)
                infoRow("cursorarrow.click", title: "모서리 클릭",
                        detail: state.cornerMonitorReady ? "손가락 하나로 트랙패드 모서리를 눌러보세요. 일반 클릭은 그대로 전달돼요." : "포인터를 손짓 창 위에 둔 다음 트랙패드 모서리를 한 손가락으로 눌러보세요.")
                Divider().padding(.leading, 52)
                infoRow("macwindow", title: "앱별 설정 확인",
                        detail: "다른 앱을 앞에 열고 제스처를 해보세요. 손짓에 돌아오면 적용된 설정을 볼 수 있어요.")
            }
        }
    }

    private func infoRow(_ icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(theme.accent).frame(width: 24)
            explanation(title, detail)
        }
        .padding(16)
    }

    private func explanation(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 14, weight: .medium))
            Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var settingsPage: some View {
        sectionLabel("시작 옵션")
        card {
            HStack(spacing: 20) {
                explanation("로그인 시 손짓 실행", "Mac에 로그인하면 손짓을 메뉴 막대에서 시작해요.")
                Toggle("로그인 시 손짓 실행", isOn: Binding(
                    get: { startup.loginStatus == .enabled || startup.loginStatus == .requiresApproval },
                    set: { startup.setLogin($0) }
                )).toggleStyle(.switch).labelsHidden()
            }
            .padding(16)
            if startup.loginStatus == .requiresApproval || startup.loginStatus == .notFound || startup.loginError != nil {
                HStack(spacing: 10) {
                    Text(startup.loginError ?? (startup.loginStatus == .requiresApproval
                         ? "로그인 항목에 등록됐어요. 시스템 설정에서 손짓을 허용해야 실행돼요."
                         : "로그인 항목을 찾을 수 없어요. 응용 프로그램 폴더에서 실행해 보세요."))
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("로그인 항목 열기") { SMAppService.openSystemSettingsLoginItems() }.controlSize(.small)
                }.padding([.horizontal, .bottom], 16)
            }
            Divider().padding(.leading, 16)
            HStack(spacing: 20) {
                explanation("단축키 상태 기억", "다음 실행 시 마지막으로 켜거나 끈 상태를 복원해요. 인식 테스트는 저장하지 않아요.")
                Toggle("단축키 상태 기억", isOn: Binding(
                    get: { startup.remembersMode },
                    set: { startup.remember($0, active: state.mode == .active) }
                )).toggleStyle(.switch).labelsHidden()
            }
            .padding(16)
        }
        HStack {
            sectionLabel("권한")
            Spacer()
            Button(action: refreshPermissions) {
                Label("상태 새로고침", systemImage: "arrow.clockwise")
            }.buttonStyle(.borderless).controlSize(.small)
        }
        card {
            permission(.postEvents, granted: state.postGranted)
            Divider().padding(.leading, 16)
            permission(.inputMonitoring, granted: state.inputGranted)
        }
        Text("앱별 예외는 손짓에서 단축키를 보낼지 정하는 설정이에요. macOS가 허용한 접근 범위는 시스템 설정에서 관리하세요.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Divider()
        HStack {
            Text("손짓 \(Self.version)")
            Spacer()
            Text("MIT License  ·  © 2026 joseph27900")
        }
        .foregroundStyle(.secondary).font(.caption)
    }

    private func permission(_ kind: GesturePermission, granted: Bool) -> some View {
        let optional = kind == .inputMonitoring
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: kind.symbol).foregroundStyle(theme.accent).frame(width: 20)
                Text(kind.title).font(.system(size: 14, weight: .medium))
                Spacer()
                Text(granted ? "허용됨" : (optional ? "선택 사항" : "설정 필요"))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(granted ? theme.accent : (optional ? Color.secondary : Color.orange))
            }
            Text(optional ? "다른 앱에서 모서리 클릭이 인식되지 않을 때 확인하세요." :
                    "앞에 있는 앱에 단축키를 보내요. 시스템 보호 기능 오버라이드는 전체 Mac과 모든 앱 제어를 허용해요.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !granted {
                HStack(spacing: 10) {
                    Button("권한 요청") { requestPermission(kind) }
                    Button("설정 열기") { openSettings(kind) }
                }.controlSize(.small)
            }
        }.padding(16)
    }
}
