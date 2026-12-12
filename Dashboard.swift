import AppKit
import SwiftUI
import ServiceManagement

enum GesturePermission: Equatable {
    case inputMonitoring, postEvents

    var title: AppText {
        switch self {
        case .inputMonitoring: return .input
        case .postEvents: return .shortcuts
        }
    }

    var symbol: String {
        switch self {
        case .inputMonitoring: return "hand.tap"
        case .postEvents: return "command"
        }
    }

    var settingsHeading: AppText {
        switch self {
        case .inputMonitoring:
            return .input
        case .postEvents:
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return version.majorVersion > 27 || version.minorVersion >= 3 ? .override : .accessibility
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

    func summary(in ui: AppLanguage) -> String {
        if sent, let shortcut = rule.shortcut { return ui[.sent(ui.shortcut(shortcut))] }
        return ui[detail]
    }

    func menuTitle(in ui: AppLanguage) -> String {
        let name = ui[gesture.label]
        return rule.shortcut.map { name + "   " + ui.shortcut($0) } ?? name
    }

    var detail: AppText {
        if sent { return .shortcutSent }
        switch rule {
        case .paused: return .rulePaused
        case .disabled: return .ruleDisabled
        case .global(nil): return .unbound
        case .global: return .globalSettings
        case .custom: return .appSettings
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
    @Published var notice: AppText?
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
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.6.2"
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var state: DashboardState
    @ObservedObject var bindings: GestureBindings
    @ObservedObject var startup: Startup
    @ObservedObject var language: LanguageSettings
    private var ui: AppLanguage { language.current }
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
    @State private var saveError: AppText?

    private var theme: SonjitTheme { SonjitTheme(scheme: scheme) }
    private var profile: AppGestureProfile? { bindings.profile(state.page.appID) }
    private var title: String {
        switch state.page {
        case .all: return ui[.allApps]
        case .app: return profile?.name ?? ui[.appSettings]
        case .test: return ui[.test]
        case .settings: return ui[.settings]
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
                            notice(ui[message], settings: !state.postGranted && state.page != .settings)
                        } else if !state.postGranted && state.page != .test && state.page != .settings {
                            notice(ui[.enableAccess], settings: true)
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
        .environment(\.locale, Locale(identifier: ui.rawValue))
        .frame(minWidth: 744, minHeight: 498)
        .tint(theme.accent)
        .onChange(of: state.page) { _, newPage in
            hover = nil
            saveError = nil
            highlighted = Gesture.available.first { bindings.profile(newPage.appID)?.bindings[$0] != nil } ?? .threeDown
        }
        .sheet(item: $target) { item in
            ShortcutEditor(bindings: bindings, target: item, language: language).tint(theme.accent)
        }
        .alert(ui[.confirmRemoval], isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { app in
            Button(ui[.remove], role: .destructive) {
                if bindings.remove(app.id) { select(.all) } else { showSaveError() }
            }
            Button(ui[.cancel], role: .cancel) {}
        } message: { app in
            Text(ui[.removeExplanation(app.name)])
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let icon {
                    Image(nsImage: icon).resizable().interpolation(.high).frame(width: 39, height: 39)
                }
                Text(ui[.appName]).font(.system(size: 23, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.88)
                Spacer(minLength: 0)
                Text(Self.version).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary).fixedSize()
            }
            .padding(.horizontal, 8).padding(.top, 17).padding(.bottom, 27)
            sectionLabel(ui[.gestures]).padding(.leading, 10).padding(.bottom, 7)
            navButton(.all, title: ui[.allApps], symbol: "square.grid.2x2.fill")
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(bindings.profiles) { app in
                        navButton(.app(app.id), title: app.name, symbol: "app", app: app)
                    }
                    Button(action: addApp) {
                        HStack(spacing: 10) {
                            Image(systemName: "plus").frame(width: 20)
                            Text(ui[.addApp]).fontWeight(.medium)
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
                    Text(ui[.recent]).foregroundStyle(.secondary).font(.caption)
                    Text(ui[detection.gesture.label]).font(.callout.weight(.medium))
                    Text(detection.summary(in: ui))
                        .foregroundStyle(.secondary).font(.caption).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(11)
                .background(theme.edge.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }
            Divider().padding(.horizontal, 6).padding(.vertical, 12)
            navButton(.test, title: ui[.test], symbol: "hand.tap")
            navButton(.settings, title: ui[.settings], symbol: "gearshape")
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
                    Image(systemName: "pause.circle").accessibilityLabel(ui[.paused])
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
            guard let app = try AppPicker.choose(in: ui) else { return }
            guard bindings.add(app) else { showSaveError(); return }
            select(.app(app.id))
        } catch { saveError = error.message }
    }

    private func showSaveError() { saveError = .saveChanges }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 24, weight: .bold)).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            if let app = profile {
                Menu {
                    Button(ui[.removeApp], role: .destructive) { pendingRemoval = app }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(ui[.manageApp])
            }
            Spacer(minLength: 6)
            if state.page == .test {
                Button(ui[.endTest], action: endPreview).buttonStyle(.bordered)
            } else {
                Toggle(isOn: Binding(get: { state.mode == .active }, set: { $0 ? enable() : disable() })) {
                    Text(ui[state.mode.title]).font(.system(size: 13, weight: .medium))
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
            if settings { Button(ui[.permissionSettings]) { select(.settings) }.controlSize(.small) }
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
        GestureBanner(ui: ui, overline: ui[.preview], gesture: focus, caption: sourceLabel(rule),
                      shortcut: rule.shortcut.map(ui.shortcut))
        if let app = profile {
            HStack {
                Text(paused ? ui[.pausedHint] : ui[.appHint])
                    .foregroundStyle(.secondary).font(.callout)
                Spacer()
                Toggle(ui[.enableApp], isOn: Binding(get: { !app.paused }, set: { enabled in
                    if !bindings.setPaused(!enabled, in: app.id) { showSaveError() }
                }))
                .toggleStyle(.switch).fixedSize().controlSize(.small)
            }
        }
        gestureGroup(ui[.swipes], gestures: Gesture.swipes, showHint: true)
            .disabled(paused || bindings.loadError != nil)
        gestureGroup(ui[.corners], gestures: Corner.allCases.map(Gesture.corner))
            .disabled(paused || bindings.loadError != nil)
    }

    private func sourceLabel(_ rule: GestureRule) -> String {
        switch rule {
        case .global(nil): return ui[.noShortcut]
        case .global: return profile == nil ? ui[.globalShortcut] : ui[.useGlobal]
        case .custom: return ui[.customOnly]
        case .disabled: return ui[.appOff]
        case .paused: return ui[.appPaused]
        }
    }

    private func gestureGroup(_ title: String, gestures: [Gesture], showHint: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                sectionLabel(title)
                Spacer()
                if showHint {
                    Text(ui[.rowHint]).font(.caption).foregroundStyle(.secondary)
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
                    Text(ui[gesture.label]).font(.system(size: 14, weight: .medium))
                    Spacer(minLength: 4)
                    if case .global = rule, appID != nil {
                        Text(ui[.global]).font(.caption).foregroundStyle(.secondary)
                    } else if case .custom = rule {
                        Text(ui[.custom]).font(.caption.weight(.medium)).foregroundStyle(theme.accent)
                    }
                    if let shortcut = rule.shortcut {
                        Keycap(text: ui.shortcut(shortcut))
                    } else if rule == .paused || rule == .disabled {
                        Text(rule == .paused ? ui[.paused] : ui[.appOff])
                            .font(.callout).foregroundStyle(.secondary)
                    } else {
                        Label(ui[.assign], systemImage: "plus").font(.callout.weight(.medium)).foregroundStyle(theme.accent)
                    }
                }
                .padding(.leading, 16).padding(.trailing, 10).frame(height: 43)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(ui[.editHint])
            Menu {
                Button(ui[.assignShortcut], action: edit)
                if let app = profile {
                    Button(ui[.useGlobal]) { apply(.remove, to: gesture) }
                        .disabled(app.bindings[gesture] == nil && !app.disabled.contains(gesture))
                    if app.disabled.contains(gesture) {
                        Button(ui[.enableGesture]) { apply(.resume, to: gesture) }
                    } else {
                        Button(ui[.disableGesture]) { apply(.disable, to: gesture) }
                    }
                } else {
                    if let original = GestureBindings.factoryGlobal[gesture] {
                        Button(ui[.restore] + "  ·  " + ui.shortcut(original)) { apply(.restoreDefault, to: gesture) }
                            .disabled(original == rule.shortcut)
                    }
                    Button(ui[.removeShortcut], role: .destructive) { apply(.remove, to: gesture) }
                        .disabled(rule.shortcut == nil)
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 22, height: 26).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.trailing, 12)
            .accessibilityLabel(ui[.options(gesture.label)])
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
        GestureBanner(ui: ui, overline: last?.app ?? ui[.test], gesture: last?.gesture,
                      caption: ui[last?.detail ?? .tryGesture],
                      shortcut: last?.rule.shortcut.map(ui.shortcut), large: true)
        if state.mode != .preview {
            Button(ui[.startTest], action: startPreview)
        } else {
            card {
                infoRow("hand.tap", title: ui[.noDelivery],
                        detail: state.session.resumeAfterPreview ? ui[.resumeAfter] : ui[.stayOff])
                Divider().padding(.leading, 52)
                infoRow("cursorarrow.click", title: ui[.corners],
                        detail: state.cornerMonitorReady ? ui[.tryCorner] : ui[.localCorner])
                Divider().padding(.leading, 52)
                infoRow("macwindow", title: ui[.checkApp],
                        detail: ui[.tryApp])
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

    private var languagePicker: some View {
        card {
            HStack(spacing: 12) {
                Image(systemName: "globe").foregroundStyle(theme.accent)
                Text(ui[.language]).font(.system(size: 14, weight: .medium))
                Spacer(minLength: 4)
                Picker(ui[.language], selection: Binding(
                    get: { language.choice }, set: { language.select($0) }
                )) {
                    ForEach(LanguageChoice.allCases, id: \.self) { value in
                        Text(value.title(in: ui)).tag(value)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 266, alignment: .trailing)
            }
            .padding(16)
        }
    }

    @ViewBuilder private var settingsPage: some View {
        languagePicker
        sectionLabel(ui[.startup])
        card {
            HStack(spacing: 20) {
                explanation(ui[.login], ui[.loginHint])
                Toggle(ui[.login], isOn: Binding(
                    get: { startup.loginStatus == .enabled || startup.loginStatus == .requiresApproval },
                    set: { startup.setLogin($0) }
                )).toggleStyle(.switch).labelsHidden()
            }
            .padding(16)
            if startup.loginStatus == .requiresApproval || startup.loginStatus == .notFound || startup.loginError != nil {
                HStack(spacing: 10) {
                    Text(ui[startup.loginError ?? (startup.loginStatus == .requiresApproval
                         ? .loginApproval : .loginNotFound)])
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(ui[.loginItems]) { SMAppService.openSystemSettingsLoginItems() }.controlSize(.small)
                }.padding([.horizontal, .bottom], 16)
            }
            Divider().padding(.leading, 16)
            HStack(spacing: 20) {
                explanation(ui[.remember], ui[.rememberHint])
                Toggle(ui[.remember], isOn: Binding(
                    get: { startup.remembersMode },
                    set: { startup.remember($0, active: state.mode == .active) }
                )).toggleStyle(.switch).labelsHidden()
            }
            .padding(16)
        }
        HStack {
            sectionLabel(ui[.permissions])
            Spacer()
            Button(action: refreshPermissions) {
                Label(ui[.refresh], systemImage: "arrow.clockwise")
            }.buttonStyle(.borderless).controlSize(.small)
        }
        card {
            permission(.postEvents, granted: state.postGranted)
            Divider().padding(.leading, 16)
            permission(.inputMonitoring, granted: state.inputGranted)
        }
        Text(ui[.accessHint])
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Divider()
        HStack {
            Text(ui[.appName] + " " + Self.version)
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
                Text(ui[kind.title]).font(.system(size: 14, weight: .medium))
                Spacer()
                Text(granted ? ui[.allowed] : (optional ? ui[.optional] : ui[.required]))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(granted ? theme.accent : (optional ? Color.secondary : Color.orange))
            }
            Text(ui[optional ? .inputHint : .shortcutHint])
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !granted {
                HStack(spacing: 10) {
                    Button(ui[.request]) { requestPermission(kind) }
                    Button(ui[.openSettings]) { openSettings(kind) }
                }.controlSize(.small)
            }
        }.padding(16)
    }
}
