import AppKit
import SwiftUI
import Combine

final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let screen = DashboardState()
    private let language = LanguageSettings()
    private var ui: AppLanguage { language.current }
    private var languageObservers = Set<AnyCancellable>()
    private var menuItems: [(NSMenuItem, AppText)] = []
    private let bindings = GestureBindings()
    private lazy var startup = Startup()
    private var dashboardWindow: NSWindow?
    private var dashboardFrame: NSRect?
    private var statusItem: NSStatusItem?
    private let menuStatus = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let menuLatest = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    private var trackpad: Trackpad?
    private var acceptFramesAfter = Double.infinity
    private var localClickMonitor: Any?
    private lazy var cornerClicks = CornerClicks { [weak self] gesture in
        self?.handle(gesture) ?? false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenus()
        language.$current
            .sink { [weak self] in self?.updateMenuLanguage($0) }
            .store(in: &languageObservers)
        NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.language.refresh() }
            .store(in: &languageObservers)
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.receiveLocalClick(event)
            return event
        }
        refreshPermissions()
        if startup.shouldRestore {
            if screen.postGranted && bindings.loadError == nil {
                _ = begin(.active)
            } else if !screen.postGranted {
                screen.notice = .restoreAccess
            }
        }
        // A configured login item normally stays in the menu bar. Surface failures immediately.
        if startup.loginStatus != .enabled || screen.notice != nil || bindings.loadError != nil {
            showDashboard()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        language.refresh()
        refreshPermissions()
        startup.refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showDashboard()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === dashboardWindow else { return }
        if screen.page == .test { finishPreview() }
        // Keep the lightweight state and frame, release the SwiftUI hierarchy.
        dashboardFrame = window.frame
        window.delegate = nil
        dashboardWindow = nil
        NSApp.setActivationPolicy(.accessory)
    }

    private func installMenus() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = menuBarIcon()
        item.button?.imagePosition = .imageLeading
        statusItem = item

        let menu = NSMenu()
        addItem(.openSonjit, #selector(showDashboard), to: menu)
        menu.addItem(.separator())
        menu.addItem(menuStatus)
        menu.addItem(menuLatest)
        menu.addItem(.separator())
        addItem(.startTest, #selector(preview), to: menu)
        addItem(.turnOn, #selector(enable), to: menu)
        addItem(.turnOff, #selector(turnOff), to: menu)
        menu.addItem(.separator())
        addItem(.quit, #selector(quit), to: menu)
        item.menu = menu

        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        addItem(.quitSonjit, #selector(quit), key: "q", to: appMenu)
        NSApp.mainMenu = mainMenu
    }

    private func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 15, height: 14), flipped: false) { _ in
            NSColor.black.setFill()
            for (index, height) in [CGFloat(7), 11, 7].enumerated() {
                let rect = CGRect(x: 2 + CGFloat(index) * 4, y: (14 - height) / 2, width: 2.2, height: height)
                NSBezierPath(roundedRect: rect, xRadius: 1.1, yRadius: 1.1).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func updateMenuLanguage(_ ui: AppLanguage) {
        statusItem?.button?.title = ui[.appName]
        statusItem?.button?.toolTip = ui[.menuHint]
        dashboardWindow?.title = ui[.appName]
        NSApp.mainMenu?.items.first?.title = ui[.appName]
        for (item, text) in menuItems { item.title = ui[text] }
        updateMenuStatus(ui)
    }

    private func updateMenuStatus(_ ui: AppLanguage) {
        menuStatus.title = ui[screen.mode.title]
        menuLatest.title = screen.detection?.menuTitle(in: ui) ?? ui[.noRecent]
    }

    private func addItem(_ title: AppText, _ action: Selector, key: String = "", to menu: NSMenu) {
        let item = menu.addItem(withTitle: ui[title], action: action, keyEquivalent: key)
        menuItems.append((item, title))
        item.target = self
    }

    @objc private func showDashboard() {
        if dashboardWindow == nil {
            let dashboard = Dashboard(
                state: screen, bindings: bindings, startup: startup, language: language,
                startPreview: { [weak self] in self?.preview() },
                endPreview: { [weak self] in self?.finishPreview() },
                enable: { [weak self] in self?.enable() },
                disable: { [weak self] in self?.turnOff() },
                requestPermission: { [weak self] in self?.requestPermission($0) },
                openSettings: { [weak self] in self?.openSettings($0) },
                refreshPermissions: { [weak self] in
                    self?.refreshPermissions()
                    self?.startup.refresh()
                }
            )
            let window = NSWindow(contentViewController: NSHostingController(rootView: dashboard))
            window.title = ui[.appName]
            window.titleVisibility = .hidden
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 750, height: 550)
            window.setContentSize(NSSize(width: 904, height: 716))
            if let frame = dashboardFrame,
               let display = NSScreen.screens.first(where: { $0.visibleFrame.intersects(frame) }) {
                window.setFrame(window.constrainFrameRect(frame, to: display), display: false)
            } else {
                window.center()
            }
            window.delegate = self
            dashboardWindow = window
        }
        refreshPermissions()
        startup.refresh()
        NSApp.setActivationPolicy(.regular)
        dashboardWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func refreshPermissions() {
        let inputGranted = CGPreflightListenEventAccess()
        let postGranted = CGPreflightPostEventAccess()
        let changed = inputGranted != screen.inputGranted || postGranted != screen.postGranted
        if inputGranted != screen.inputGranted { screen.inputGranted = inputGranted }
        if postGranted != screen.postGranted { screen.postGranted = postGranted }

        if screen.mode == .active && !postGranted {
            stopMonitoring()
            screen.notice = .lostAccess
        } else if changed {
            configureCornerMonitor()
            screen.notice = nil
        }
    }

    private func requestPermission(_ permission: GesturePermission) {
        let allowed: Bool
        switch permission {
        case .inputMonitoring: allowed = CGPreflightListenEventAccess() || CGRequestListenEventAccess()
        case .postEvents: allowed = CGPreflightPostEventAccess() || CGRequestPostEventAccess()
        }
        refreshPermissions()
        if !allowed {
            screen.notice = .requestAccess(permission.settingsHeading)
        }
    }

    private func openSettings(_ permission: GesturePermission) {
        screen.notice = .checkSettings(permission.settingsHeading)
        if let url = permission.settingsURL, NSWorkspace.shared.open(url) { return }
        if let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.open(settings)
        }
    }

    @objc private func preview() {
        showDashboard()
        if screen.page != .test { screen.beforeTest = screen.page }
        screen.page = .test
        if screen.mode != .preview { _ = begin(.preview) }
    }

    private func finishPreview() {
        if screen.page == .test { screen.page = screen.beforeTest }
        guard screen.mode == .preview else { return }
        refreshPermissions()
        let restore = screen.session.afterPreview(permitted: screen.postGranted)
        if restore == .active && begin(.active) { return }
        let failure = restore == .active ? screen.notice : nil
        stopMonitoring()
        screen.notice = failure
    }

    @objc private func enable() {
        refreshPermissions()
        if !screen.postGranted { requestPermission(.postEvents) }
        guard screen.postGranted else { return }
        if begin(.active) {
            startup.record(active: true)
            if screen.page == .test { screen.page = screen.beforeTest }
        }
    }

    private func begin(_ mode: GestureMode) -> Bool {
        guard bindings.loadError == nil || mode == .preview else { return false }
        if trackpad == nil { trackpad = Trackpad() }
        guard let trackpad, trackpad.start() else {
            screen.notice = .trackpadFailed
            return false
        }
        screen.notice = nil
        screen.detection = nil
        acceptFramesAfter = ProcessInfo.processInfo.systemUptime
        TouchProcessor.shared.reset(at: acceptFramesAfter)
        screen.session.enter(mode)
        updateMenuStatus(ui)
        configureCornerMonitor()
        if mode == .active && !screen.cornerMonitorReady {
            screen.notice = .cornersFailed
        }
        return true
    }

    private func configureCornerMonitor() {
        switch screen.mode {
        case .active:
            screen.cornerMonitorReady = cornerClicks.start(at: acceptFramesAfter, replacingClicks: true)
        case .preview where screen.inputGranted || screen.postGranted:
            screen.cornerMonitorReady = cornerClicks.start(at: acceptFramesAfter, replacingClicks: false)
        default:
            cornerClicks.stop()
            screen.cornerMonitorReady = false
        }
    }

    @objc private func turnOff() {
        startup.record(active: false)
        if screen.page == .test { screen.page = screen.beforeTest }
        stopMonitoring()
    }

    private func stopMonitoring() {
        acceptFramesAfter = .infinity
        TouchProcessor.shared.reset()
        screen.session.enter(.off)
        screen.detection = nil
        screen.notice = nil
        configureCornerMonitor()
        trackpad?.stop()
        updateMenuStatus(ui)
    }

    func receive(_ gesture: Gesture, at time: TimeInterval) {
        // A queued swipe must never cross an off/preview/active transition.
        guard time >= acceptFramesAfter,
              ProcessInfo.processInfo.systemUptime - time < 0.15 else { return }
        _ = handle(gesture)
    }

    private func receiveLocalClick(_ event: NSEvent) {
        guard screen.mode == .preview, !screen.cornerMonitorReady, event.window === dashboardWindow,
              let frame = TouchProcessor.shared.snapshot(),
              let corner = Corner.atClick(frame: frame, time: ProcessInfo.processInfo.systemUptime, startedAt: acceptFramesAfter) else { return }
        _ = handle(.corner(corner))
    }

    private func handle(_ gesture: Gesture) -> Bool {
        guard screen.mode != .off else { return false }

        let frontmost = NSWorkspace.shared.frontmostApplication
        let rule = bindings.rule(for: gesture, in: frontmost?.bundleIdentifier)
        let shortcut = rule.shortcut
        let canSend = screen.mode == .active && frontmost != nil && frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier
        let sent = canSend && (shortcut?.send() ?? false)
        if canSend && shortcut != nil && !sent {
            screen.notice = .shortcutFailed
        }

        let detection = GestureDetection(gesture: gesture, rule: rule, app: frontmost?.localizedName, sent: sent)
        if detection != screen.detection {
            screen.detection = detection
            menuLatest.title = detection.menuTitle(in: ui)
        }
        return sent
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        stopMonitoring()
    }
}

let appController = AppController()
if CommandLine.arguments.contains("--check-trackpad") {
    guard let trackpad = Trackpad(), trackpad.start() else {
        print("Built-in trackpad stream could not start.")
        exit(1)
    }
    trackpad.stop()
    print("Built-in trackpad stream started and stopped.")
    exit(0)
}
if CommandLine.arguments.contains("--check-corners") || CommandLine.arguments.contains("--check-corner-preview") {
    let monitor = CornerClicks { _ in false }
    let replacingClicks = CommandLine.arguments.contains("--check-corners")
    let trusted = replacingClicks ? CGPreflightPostEventAccess() : CGPreflightListenEventAccess()
    guard monitor.start(at: ProcessInfo.processInfo.systemUptime, replacingClicks: replacingClicks) else {
        print("The session click monitor could not start (event permission: \(trusted)).")
        exit(1)
    }
    monitor.stop()
    print("The session click monitor started and stopped.")
    exit(0)
}
let app = NSApplication.shared
app.delegate = appController
app.setActivationPolicy(.accessory)
app.run()
