import AppKit
import Carbon
import ServiceManagement

final class TestLogin: LoginService {
    var status: SMAppService.Status = .notRegistered
    var needsApproval = false
    var fail = false
    var calls = 0
    func register() throws {
        calls += 1
        if fail { throw CocoaError(.fileWriteNoPermission) }
        status = needsApproval ? .requiresApproval : .enabled
    }
    func unregister() throws {
        calls += 1
        status = .notRegistered
    }
}

@main
enum Checks {
    static func main() throws {
        let name = "local.sonjit.checks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let brave = "com.brave.Browser", comet = "ai.perplexity.comet", editor = "com.apple.TextEdit"
        let oldKey = "appGestureProfiles", newKey = "gestureSettings.v2"
        let custom = Shortcut(key: CGKeyCode(kVK_ANSI_A), flags: .maskCommand, keyLabel: "A")
        let alternate = Shortcut(key: CGKeyCode(kVK_ANSI_N), flags: [.maskCommand, .maskShift], keyLabel: "N")
        let fresh = GestureBindings(defaults: defaults)
        precondition(fresh.loadError == nil && fresh.global.count == 4 && Gesture.available.count == 8)
        precondition(fresh.profiles.map(\.id) == [brave, comet])
        for id in [brave, comet, editor, nil] {
            precondition(fresh.shortcut(for: .threeDown, in: id)?.display == "⌘W")
            precondition(fresh.shortcut(for: .fourDown, in: id)?.display == "⌘M")
            precondition(fresh.shortcut(for: .corner(.topLeft), in: id)?.display == "⌘Q")
            precondition(fresh.shortcut(for: .corner(.topRight), in: id)?.display == "⇧⌘5")
            precondition(fresh.shortcut(for: .corner(.bottomRight), in: id) == nil)
        }
        for id in [brave, comet] {
            precondition(fresh.shortcut(for: .threeLeft, in: id)?.display == "⌥⌘→")
            precondition(fresh.shortcut(for: .threeRight, in: id)?.display == "⌥⌘←")
            precondition(fresh.shortcut(for: .corner(.bottomLeft), in: id)?.display == "⌘T")
        }
        precondition(fresh.shortcut(for: .threeLeft, in: editor) == nil)
        print("PASS 0.5 defaults and gesture scope")

        let legacy = Data(#"[{"name":"TextEdit","id":"com.apple.TextEdit","bindings":[{"corner":{"_0":"bottomRight"}},{"key":0,"modifiers":1048576,"display":"⌘A"}]},{"name":"Brave","id":"com.brave.Browser","bindings":[]}]"#.utf8)
        defaults.set(legacy, forKey: oldKey)
        let store = GestureBindings(defaults: defaults)
        precondition(store.profiles.map(\.id) == [editor, brave] && store.global == fresh.global)
        precondition(store.shortcut(for: .corner(.bottomRight), in: editor) == custom)
        precondition(store.shortcut(for: .threeLeft, in: brave) == nil)
        precondition(defaults.data(forKey: newKey) == nil)
        precondition(store.add(AppGestureProfile(id: editor, name: "Duplicate")))
        precondition(store.profiles.count == 2 && store.profiles[0].name == "TextEdit")
        precondition(store.add(AppGestureProfile(id: comet, name: "Comet")))
        precondition(store.change(.assign(custom), for: .threeDown, in: editor))
        precondition(store.change(.assign(alternate), for: .threeDown, in: nil))
        precondition(store.rule(for: .threeDown, in: editor) == .custom(custom))
        precondition(store.shortcut(for: .threeDown, in: brave) == alternate)
        precondition(store.change(.disable, for: .threeDown, in: editor))
        precondition(store.change(.disable, for: .threeRight, in: brave))
        precondition(store.change(.assign(alternate), for: .threeRight, in: nil))
        precondition(store.change(.remove, for: .corner(.topLeft), in: nil))
        precondition(store.setPaused(true, in: comet))
        let reloaded = GestureBindings(defaults: defaults)
        precondition(reloaded.profiles == store.profiles && reloaded.global == store.global)
        precondition(reloaded.shortcut(for: .corner(.topLeft), in: nil) == nil)
        precondition(reloaded.rule(for: .threeDown, in: editor) == .disabled)
        precondition(reloaded.shortcut(for: .threeRight, in: brave) == nil)
        precondition(reloaded.shortcut(for: .threeRight, in: editor) == alternate)
        precondition(Gesture.available.allSatisfy { reloaded.rule(for: $0, in: comet) == .paused })
        precondition(reloaded.setPaused(false, in: comet))
        precondition(reloaded.shortcut(for: .threeDown, in: comet) == alternate)
        precondition(reloaded.change(.resume, for: .threeDown, in: editor))
        precondition(reloaded.shortcut(for: .threeDown, in: editor) == custom)
        precondition(reloaded.change(.remove, for: .threeDown, in: editor))
        precondition(reloaded.shortcut(for: .threeDown, in: editor) == alternate)
        precondition(reloaded.change(.restoreDefault, for: .threeDown, in: nil))
        precondition(reloaded.shortcut(for: .threeDown, in: editor)?.display == "⌘W")
        precondition(reloaded.remove(editor) && reloaded.remove(brave) && reloaded.remove(comet))
        precondition(GestureBindings(defaults: defaults).profiles.isEmpty)
        precondition(defaults.data(forKey: oldKey) == legacy)
        defaults.removeObject(forKey: newKey)
        defaults.set(Data("[]".utf8), forKey: oldKey)
        precondition(GestureBindings(defaults: defaults).profiles.isEmpty)
        for key in [oldKey, newKey] {
            defaults.set(Data("invalid".utf8), forKey: key)
            let failed = GestureBindings(defaults: defaults)
            precondition(failed.loadError != nil && failed.global.isEmpty)
            precondition(!failed.change(.assign(custom), for: .threeDown, in: nil))
            precondition(defaults.data(forKey: key) == Data("invalid".utf8))
        }
        print("PASS migration, edits, inheritance, exceptions, pause, persistence and corrupt data protection")

        let login = TestLogin()
        let startup = Startup(defaults: defaults, service: login)
        precondition(login.calls == 0 && !startup.shouldRestore)
        startup.setLogin(true)
        startup.setLogin(true)
        precondition(startup.loginStatus == .enabled && login.calls == 1)
        startup.record(active: true)
        precondition(Startup(defaults: defaults, service: login).shouldRestore)
        startup.setLogin(false)
        login.needsApproval = true
        startup.setLogin(true)
        precondition(startup.loginStatus == .requiresApproval)
        login.status = .enabled
        startup.refresh()
        precondition(startup.loginStatus == .enabled)
        startup.setLogin(false)
        login.fail = true
        startup.setLogin(true)
        precondition(startup.loginError != nil && startup.loginStatus == .notRegistered)
        startup.remember(false, active: true)
        startup.record(active: true)
        precondition(!Startup(defaults: defaults, service: login).shouldRestore)
        startup.remember(true, active: true)
        precondition(startup.shouldRestore)
        startup.record(active: false)
        precondition(!startup.shouldRestore)
        var session = GestureSession()
        session.enter(.preview)
        precondition(session.afterPreview(permitted: true) == .off)
        session.enter(.active)
        session.enter(.preview)
        session.enter(.preview)
        precondition(session.afterPreview(permitted: true) == .active)
        precondition(session.afterPreview(permitted: false) == .off)
        print("PASS login service simulation, restoration and preview state")

        for (x, y, corner) in [(0.07, 0.92, Corner.topLeft), (0.94, 0.92, .topRight),
                              (0.07, 0.09, .bottomLeft), (0.94, 0.09, .bottomRight)] {
            let frame = TouchFrame(time: 100, contacts: [Contact(id: 1, x: x, y: y)])
            precondition(Corner.atClick(frame: frame, time: 100.01, startedAt: 99) == corner)
            precondition(Corner.atClick(frame: frame, time: 101, startedAt: 99) == nil)
        }
        for (gesture, fingers, dx, dy) in [(Gesture.threeDown, 3, 0.0, -0.2), (.fourDown, 4, 0, -0.2),
                                            (.threeLeft, 3, -0.15, 0), (.threeRight, 3, 0.15, 0)] {
            var recognizer = SwipeRecognizer()
            func frame(_ t: Double, _ x: Double, _ y: Double) -> TouchFrame {
                let contacts = (0..<fingers).map { Contact(id: Int32($0), x: x + 0.3 + Double($0) * 0.05, y: 0.5 + y) }
                return TouchFrame(time: t, contacts: contacts)
            }
            precondition(recognizer.receive(frame(0, 0, 0)) == nil)
            precondition(recognizer.receive(frame(0.03, dx, dy)) == gesture)
            precondition(recognizer.receive(frame(0.06, dx, dy)) == nil)
        }
        print("PASS all swipe and corner recognizers")
        checkInput()
        checkLanguages()
    }
}
