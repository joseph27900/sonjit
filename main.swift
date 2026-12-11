import AppKit
import SwiftUI

final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let screen = DashboardState()
    private let bindings = GestureBindings()
    private var dashboardWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private let menuStatus = NSMenuItem(title: "꺼짐", action: nil, keyEquivalent: "")
    private let menuLatest = NSMenuItem(title: "최근 제스처 없음", action: nil, keyEquivalent: "")

    private var trackpad: Trackpad?
    private var acceptFramesAfter = Double.infinity
    private var recognizer = SwipeRecognizer()
    private var localClickMonitor: Any?
    private lazy var cornerClicks = CornerClicks { [weak self] gesture in
        self?.handle(gesture) ?? false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenus()
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.receiveLocalClick(event)
            return event
        }
        showDashboard()
    }

    func applicationDidBecomeActive(_ notification: Notification) { refreshPermissions() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showDashboard()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if screen.mode == .preview { turnOff() }
        NSApp.setActivationPolicy(.accessory)
    }

    private func installMenus() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "손짓"
        item.button?.image = menuBarIcon()
        item.button?.imagePosition = .imageLeading
        item.button?.toolTip = "손짓 · 트랙패드 제스처"
        statusItem = item

        let menu = NSMenu()
        addItem("손짓 열기", #selector(showDashboard), to: menu)
        menu.addItem(.separator())
        menu.addItem(menuStatus)
        menu.addItem(menuLatest)
        menu.addItem(.separator())
        addItem("인식 테스트 시작", #selector(preview), to: menu)
        addItem("단축키 켜기", #selector(enable), to: menu)
        addItem("끄기", #selector(turnOff), to: menu)
        menu.addItem(.separator())
        addItem("종료", #selector(quit), to: menu)
        item.menu = menu

        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        addItem("손짓 종료", #selector(quit), key: "q", to: appMenu)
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

    private func addItem(_ title: String, _ action: Selector, key: String = "", to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
    }

    @objc private func showDashboard() {
        if dashboardWindow == nil {
            let dashboard = Dashboard(
                state: screen,
                bindings: bindings,
                startPreview: { [weak self] in self?.begin(.preview) },
                enable: { [weak self] in self?.enable() },
                disable: { [weak self] in self?.turnOff() },
                requestPermission: { [weak self] in self?.requestPermission($0) },
                openSettings: { [weak self] in self?.openSettings($0) },
                refreshPermissions: { [weak self] in self?.refreshPermissions() }
            )
            let window = NSWindow(contentViewController: NSHostingController(rootView: dashboard))
            window.title = "손짓"
            window.titleVisibility = .hidden
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 670, height: 540)
            window.setContentSize(NSSize(width: 770, height: 635))
            window.center()
            window.delegate = self
            dashboardWindow = window
        }
        refreshPermissions()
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
            begin(.preview)
            screen.notice = "단축키 실행 권한을 다시 허용해야 해요. 인식 테스트로 전환했어요."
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
            screen.notice = "macOS 안내가 뜨면 권한을 허용하세요. 안내가 없으면 설정 열기에서 ‘\(permission.settingsHeading)’ 항목을 확인하세요."
        }
    }

    private func openSettings(_ permission: GesturePermission) {
        screen.notice = "개인정보 보호 및 보안에서 ‘\(permission.settingsHeading)’ 항목을 열고 손짓을 허용한 뒤 돌아오세요."
        if let url = permission.settingsURL, NSWorkspace.shared.open(url) { return }
        if let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.open(settings)
        }
    }

    @objc private func preview() {
        showDashboard()
        begin(.preview)
    }

    @objc private func enable() {
        refreshPermissions()
        if !screen.postGranted { requestPermission(.postEvents) }
        guard screen.postGranted else { return }
        begin(.active)
    }

    private func begin(_ mode: GestureMode) {
        if trackpad == nil { trackpad = Trackpad() }
        guard let trackpad, trackpad.start() else {
            screen.notice = "내장 트랙패드를 시작할 수 없어요."
            return
        }
        screen.notice = nil
        screen.detection = nil
        recognizer = SwipeRecognizer()
        acceptFramesAfter = ProcessInfo.processInfo.systemUptime
        screen.mode = mode
        menuStatus.title = mode.title
        menuLatest.title = "최근 제스처 없음"
        configureCornerMonitor()
        if mode == .active && !screen.cornerMonitorReady {
            screen.notice = "스와이프는 켜졌어요. 이 Mac에서 전역 모서리 클릭 제어를 시작할 수 없어요."
        }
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
        acceptFramesAfter = .infinity
        screen.mode = .off
        screen.detection = nil
        screen.notice = nil
        configureCornerMonitor()
        trackpad?.stop()
        menuStatus.title = screen.mode.title
        menuLatest.title = "최근 제스처 없음"
    }

    func receive(_ frame: TouchFrame) {
        guard frame.time >= acceptFramesAfter,
              ProcessInfo.processInfo.systemUptime - frame.time < 0.15,
              let gesture = recognizer.receive(frame) else { return }
        _ = handle(gesture)
    }

    private func receiveLocalClick(_ event: NSEvent) {
        guard screen.mode == .preview, !screen.cornerMonitorReady, event.window === dashboardWindow,
              let frame = LatestTouchFrame.shared.snapshot(),
              let corner = Corner.atClick(frame: frame, time: ProcessInfo.processInfo.systemUptime, startedAt: acceptFramesAfter) else { return }
        _ = handle(.corner(corner))
    }

    private func handle(_ gesture: Gesture) -> Bool {
        guard screen.mode != .off else { return false }

        let frontmost = NSWorkspace.shared.frontmostApplication
        let shortcut = bindings.shortcut(for: gesture, in: frontmost?.bundleIdentifier)
        let canSend = screen.mode == .active && frontmost != nil && frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier
        let sent = canSend && (shortcut?.send() ?? false)
        if canSend && shortcut != nil && !sent {
            screen.notice = "단축키를 보내지 못했어요. 위에서 단축키 실행 권한을 확인하세요."
        }

        screen.detection = GestureDetection(gesture: gesture, shortcut: shortcut?.display, sent: sent)
        menuLatest.title = shortcut.map { "\(gesture.label)   \($0.display)" } ?? gesture.label
        return sent
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        turnOff()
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
