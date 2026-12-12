import Foundation

func checkLanguages() {
    let suite = "local.sonjit.language-checks." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    // Region variants, unsupported languages and preferred-language ordering.
    precondition(AppLanguage.preferred(in: ["ko-KR", "en-US"]) == .korean)
    precondition(AppLanguage.preferred(in: ["en_GB", "ko"]) == .english)
    precondition(AppLanguage.preferred(in: ["de-DE", "ko_KR"]) == .korean)
    precondition(AppLanguage.preferred(in: ["fr"]) == .english)
    precondition(AppLanguage.preferred(in: []) == .english)

    let bindings = GestureBindings(defaults: defaults)
    let id = "com.example.editor"
    precondition(bindings.add(AppGestureProfile(id: id, name: "Test")))
    precondition(bindings.change(.disable, for: .threeDown, in: id))
    precondition(bindings.change(.remove, for: .corner(.topLeft), in: nil))
    defaults.set(true, forKey: "lastShortcutModeActive")
    let initial = defaults.persistentDomain(forName: suite)! as NSDictionary

    var system = ["ko-KR"]
    let language = LanguageSettings(defaults: defaults, preferredLanguages: { system })
    precondition(language.choice == .system && language.current == .korean)
    precondition(defaults.object(forKey: "interfaceLanguage") == nil)
    let notice = AppText.requestAccess(.override)
    precondition(language.current[notice].contains("시스템 및 앱 보호 기능 오버라이드"))
    var menuTitles = [String]()
    let observer = language.$current.sink { ui in menuTitles.append(ui[.openSonjit]) }
    defer { observer.cancel() }

    language.select(.english)
    precondition(language.current[notice].contains("System & App Protection Override"))
    precondition(language.current[GestureMode.active.title] == "Shortcuts on")
    precondition(language.current[Gesture.threeDown.label] == "Three-finger swipe down")
    precondition(LanguageSettings(defaults: defaults, preferredLanguages: { ["ko"] }).current == .english)
    language.select(.english)
    language.refresh()
    precondition(menuTitles == ["손짓 열기", "Open Sonjit"])
    language.select(.korean)
    system = ["en-US"]
    language.refresh()
    precondition(language.current == .korean)
    precondition(LanguageSettings(defaults: defaults, preferredLanguages: { ["en"] }).current == .korean)
    language.select(.system)
    precondition(language.current == .english)
    system = ["ko"]
    language.refresh()
    precondition(language.current == .korean)
    precondition(menuTitles == ["손짓 열기", "Open Sonjit", "손짓 열기", "Open Sonjit", "손짓 열기"])
    precondition(LanguageSettings(defaults: defaults).choice == .system)

    for ui in [AppLanguage.korean, .english] {
        precondition(Set(Gesture.available.map { ui[$0.label] }).count == 8)
        precondition(LanguageChoice.korean.title(in: ui) == "한국어")
        precondition(LanguageChoice.english.title(in: ui) == "English")
        for shortcut in bindings.global.values {
            precondition(ui.shortcut(shortcut) == shortcut.display)
        }
    }
    let old = Shortcut(key: 250, flags: .maskCommand, keyLabel: "키 250")
    precondition(AppLanguage.english.shortcut(old) == "⌘Key 250")
    precondition(AppLanguage.korean.shortcut(old) == "⌘키 250")
    precondition(old.display == "⌘키 250")
    defaults.set("invalid", forKey: "interfaceLanguage")
    let unknown = LanguageSettings(defaults: defaults, preferredLanguages: { ["en-GB"] })
    precondition(unknown.choice == .system && unknown.current == .english)

    var final = defaults.persistentDomain(forName: suite)!
    final.removeValue(forKey: "interfaceLanguage")
    precondition(initial.isEqual(to: final))
    precondition(GestureBindings(defaults: defaults).rule(for: .threeDown, in: id) == .disabled)
    print("PASS language selection, menu updates, restoration, fallback and preference isolation")
}
