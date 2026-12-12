import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

struct EditingTarget: Identifiable {
    let id = UUID()
    let gesture: Gesture
    let appID: String?
}

enum AppPicker {
    static func choose(in ui: AppLanguage) throws(PickerError) -> AppGestureProfile? {
        let panel = NSOpenPanel()
        panel.title = ui[.chooseApp]
        panel.prompt = ui[.add]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard let app = Bundle(url: url), let id = app.bundleIdentifier, !id.isEmpty else {
            throw PickerError(message: .missingIdentifier)
        }
        guard id != Bundle.main.bundleIdentifier else {
            throw PickerError(message: .selfApp)
        }
        let name = app.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? app.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        return AppGestureProfile(id: id, name: name)
    }

    struct PickerError: Error {
        let message: AppText
    }
}

struct ShortcutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var bindings: GestureBindings
    let target: EditingTarget
    @ObservedObject var language: LanguageSettings
    private var ui: AppLanguage { language.current }
    @State private var recorded: Shortcut?
    @State private var keyMonitor: Any?
    @State private var error = false

    private var gesture: Gesture { target.gesture }
    private var app: AppGestureProfile? { bindings.profile(target.appID) }
    private var existing: Shortcut? {
        if let app { return app.bindings[gesture] }
        return bindings.global[gesture]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                GestureGlyph(gesture: gesture)
                    .foregroundStyle(SonjitTheme(scheme: scheme).accent)
                    .frame(width: 40, height: 40)
                    .background(SonjitTheme(scheme: scheme).selected, in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text(ui[gesture.label]).font(.title2.bold())
                    Text(app?.name ?? ui[.allApps]).foregroundStyle(.secondary)
                }
            }
            Button {
                if keyMonitor != nil { stopRecording() } else { startRecording() }
            } label: {
                VStack(spacing: 8) {
                    if keyMonitor != nil {
                        Text(ui[.record]).font(.headline).foregroundStyle(SonjitTheme(scheme: scheme).accent)
                        Text(ui[.stopRecording]).font(.callout)
                    } else {
                        Text((recorded ?? existing).map(ui.shortcut) ?? ui[.enterShortcut])
                            .font(.system(size: 21, weight: .semibold, design: .rounded))
                        Text(ui[.recordHelp]).font(.callout).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 86)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(
                    keyMonitor == nil ? Color.primary.opacity(0.1) : SonjitTheme(scheme: scheme).accent, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let app {
                let inherited = bindings.global[gesture].map(ui.shortcut) ?? ui[.unassigned]
                VStack(alignment: .leading, spacing: 10) {
                    Button(ui[.useGlobal] + "  ·  " + inherited) { commit(.remove) }
                    if app.disabled.contains(gesture) {
                        Button(ui[.enableGesture]) { commit(.resume) }
                    } else {
                        Button(ui[.disableGesture]) { commit(.disable) }
                    }
                }
                .disabled(keyMonitor != nil)
            } else {
                HStack {
                    Button(ui[.removeShortcut], role: .destructive) { commit(.remove) }.disabled(existing == nil)
                    if let original = GestureBindings.factoryGlobal[gesture], original != existing {
                        Button(ui[.restore] + "  ·  " + ui.shortcut(original)) { commit(.restoreDefault) }
                    }
                }
                .disabled(keyMonitor != nil)
                Text(ui[.keepOverrides])
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let key = recorded, key.flags == .maskCommand,
               key.key == CGKeyCode(kVK_ANSI_Q) || key.key == CGKeyCode(kVK_ANSI_W) {
                Label(key.key == CGKeyCode(kVK_ANSI_Q) ? ui[.willQuit] : ui[.willClose],
                      systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
            if error { Text(ui[.saveFailure]).foregroundStyle(.red) }
            Divider()
            HStack {
                Spacer()
                Button(ui[.cancel]) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(ui[.save]) {
                    if let recorded { commit(.assign(recorded)) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(recorded == nil || keyMonitor != nil)
            }
        }
        .padding(24)
        .frame(width: 416)
        .background(SonjitTheme(scheme: scheme).canvas)
        .onDisappear { stopRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecording()
        }
    }

    private func commit(_ change: BindingChange) {
        stopRecording()
        if bindings.change(change, for: gesture, in: target.appID) { dismiss() } else { error = true }
    }

    private func startRecording() {
        guard let window = NSApp.keyWindow, keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === window else { return event }
            guard !event.isARepeat else { return nil }
            let shortcut = Shortcut(recording: event)
            if event.keyCode != kVK_Escape || !shortcut.flags.isEmpty { recorded = shortcut }
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}

extension Shortcut {
    init(recording event: NSEvent) {
        let keyLabels: [Int: String] = [
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Space: "Space",
            kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "Esc",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        ]
        let keyLabel: String
        if let label = keyLabels[Int(event.keyCode)] {
            keyLabel = label
        } else if let special = event.specialKey, (NSEvent.SpecialKey.f1.rawValue...NSEvent.SpecialKey.f35.rawValue).contains(special.rawValue) {
            keyLabel = "F\(special.rawValue - NSEvent.SpecialKey.f1.rawValue + 1)"
        } else {
            let command = event.modifierFlags.intersection(.command)
            var character = event.characters(byApplyingModifiers: command) ?? ""
            if !command.isEmpty && (character.isEmpty || !character.utf8.allSatisfy({ (32...126).contains($0) })) {
                character = Self.commandKeyLabel(for: event.keyCode) ?? character
            }
            keyLabel = character.isEmpty ? "Key \(event.keyCode)" : character.uppercased()
        }
        let modifiers: [(NSEvent.ModifierFlags, CGEventFlags)] = [
            (.control, .maskControl), (.option, .maskAlternate), (.shift, .maskShift), (.command, .maskCommand),
        ]
        let flags = modifiers.reduce(into: CGEventFlags()) { result, modifier in
            if event.modifierFlags.contains(modifier.0) { result.insert(modifier.1) }
        }
        self.init(key: event.keyCode, flags: flags, keyLabel: keyLabel)
    }

    // Input methods may supply a Hangul character even for a Command key equivalent.
    private static func commandKeyLabel(for key: CGKeyCode) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return withExtendedLifetime(source) {
            let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
            guard let bytes = CFDataGetBytePtr(data) else { return nil }
            let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
            var units = [UniChar](repeating: 0, count: 8)
            var length = 0
            var deadKeyState: UInt32 = 0
            let status = UCKeyTranslate(layout, key, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState, units.count, &length, &units)
            guard status == noErr, length > 0 else { return nil }
            return String(decoding: units.prefix(length), as: UTF16.self)
        }
    }
}
