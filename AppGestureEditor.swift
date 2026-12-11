import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

struct AppGestureEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var bindings: GestureBindings
    @State private var selectedID: String?
    @State private var draftGesture: Gesture?
    @State private var draftShortcut: Shortcut?
    @State private var keyMonitor: Any?
    @State private var confirmRemoval = false
    @State private var message: String?

    private var selectedProfile: AppGestureProfile? {
        bindings.profiles.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("앱별 제스처").font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("완료") { dismiss() }
            }
            .padding(18)
            Divider()
            HStack(spacing: 0) {
                sidebar
                Divider()
                if let profile = selectedProfile {
                    editor(for: profile)
                } else {
                    Text("앱 추가를 눌러 제스처를 설정할 앱을 선택하세요.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                }
            }
            if let message {
                Divider()
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .padding(12)
            }
        }
        .frame(width: 690, height: 444)
        .onAppear { selectedID = bindings.profiles.first?.id }
        .onDisappear { stopRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecording()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("앱").font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: chooseApp) { Label("앱 추가", systemImage: "plus") }
            }
            .padding(.horizontal, 13)
            .padding(.top, 13)

            List(selection: Binding(get: { selectedID }, set: selectApp)) {
                ForEach(bindings.profiles) { profile in
                    Label {
                        Text(profile.name).lineLimit(1)
                    } icon: {
                        appIcon(profile.id)
                            .frame(width: 19, height: 19)
                            .accessibilityHidden(true)
                    }
                    .tag(profile.id)
                    .help(profile.id)
                }
            }
            .listStyle(.sidebar)
            .accessibilityLabel("등록된 앱")

            Button(role: .destructive) {
                stopRecording()
                confirmRemoval = true
            } label: {
                Label("앱 제거", systemImage: "minus")
            }
            .disabled(selectedProfile == nil)
            .padding([.horizontal, .bottom], 13)
            .alert("앱과 제스처를 제거할까요?", isPresented: $confirmRemoval, presenting: selectedProfile) { profile in
                Button("제거", role: .destructive) {
                    if bindings.remove(profile.id) { selectApp(bindings.profiles.first?.id) }
                    else { message = "앱을 제거하지 못했어요." }
                }
                Button("취소", role: .cancel) {}
            } message: { profile in
                Text("\(profile.name)의 앱별 제스처 설정이 삭제돼요.")
            }
        }
        .controlSize(.small)
        .frame(width: 190)
    }

    @ViewBuilder private func appIcon(_ bundleID: String) -> some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
        } else {
            Image(systemName: "app").foregroundStyle(.secondary)
        }
    }

    private func editor(for profile: AppGestureProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(profile.name).font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text("이 앱이 앞에 있을 때 앱별 제스처가 전역 단축키보다 우선해요.")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Picker("제스처", selection: Binding(get: { draftGesture }, set: { edit($0, in: profile) })) {
                    Text("제스처 선택").tag(nil as Gesture?)
                    ForEach(Gesture.available, id: \.self) { gesture in
                        Text(gesture.label).tag(Optional(gesture))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: toggleRecording) {
                    Text(recordingLabel)
                        .font(draftShortcut != nil && keyMonitor == nil ? .system(.body, design: .monospaced) : .body)
                        .lineLimit(1)
                        .frame(minWidth: 94)
                }
                .accessibilityLabel(recordingLabel)
                .help("클릭한 뒤 키를 누르세요. Esc를 단독으로 누르면 입력을 취소해요.")
                .disabled(draftGesture == nil)

                Button("저장") { saveDraft(for: profile) }
                    .buttonStyle(.borderedProminent)
                    .disabled(draftGesture == nil || draftShortcut == nil || keyMonitor != nil)
            }

            Divider()
            if profile.bindings.isEmpty {
                Text("등록된 제스처가 없어요.")
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Gesture.available, id: \.self) { gesture in
                            if let shortcut = profile.bindings[gesture] {
                                bindingRow(gesture, shortcut: shortcut, profile: profile)
                                Divider()
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func bindingRow(_ gesture: Gesture, shortcut: Shortcut, profile: AppGestureProfile) -> some View {
        HStack(spacing: 10) {
            Text(gesture.label)
            Spacer()
            Text(shortcut.display)
                .font(.system(.callout, design: .monospaced).weight(.medium))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
            Button("편집") { edit(gesture, in: profile) }
                .accessibilityLabel("\(gesture.label) 편집")
            Button("삭제", role: .destructive) {
                if bindings.set(nil, for: gesture, in: profile.id) {
                    if draftGesture == gesture { edit(nil, in: profile) }
                    message = nil
                } else {
                    message = "제스처를 삭제하지 못했어요."
                }
            }
            .accessibilityLabel("\(gesture.label) 삭제")
        }
        .controlSize(.small)
        .padding(.vertical, 7)
    }

    private func selectApp(_ id: String?) {
        stopRecording()
        selectedID = id
        draftGesture = nil
        draftShortcut = nil
        message = nil
    }

    private func chooseApp() {
        stopRecording()
        let panel = NSOpenPanel()
        panel.title = "제스처를 설정할 앱 선택"
        panel.prompt = "추가"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let app = Bundle(url: url), let id = app.bundleIdentifier, !id.isEmpty else {
            message = "이 앱의 번들 식별자를 확인할 수 없어요."
            return
        }
        guard id != Bundle.main.bundleIdentifier else {
            message = "손짓을 열어 둔 상태에서는 단축키를 보내지 않아요."
            return
        }
        let name = app.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? app.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        if bindings.add(AppGestureProfile(id: id, name: name)) { selectApp(id) }
        else { message = "앱을 추가하지 못했어요." }
    }

    private func edit(_ gesture: Gesture?, in profile: AppGestureProfile) {
        stopRecording()
        draftGesture = gesture
        draftShortcut = gesture.flatMap { profile.bindings[$0] }
        message = nil
    }

    private func saveDraft(for profile: AppGestureProfile) {
        guard let draftGesture, let draftShortcut else { return }
        if bindings.set(draftShortcut, for: draftGesture, in: profile.id) {
            edit(nil, in: profile)
        } else {
            message = "제스처를 저장하지 못했어요."
        }
    }

    private var recordingLabel: String {
        if keyMonitor != nil { return "키를 누르세요" }
        return draftShortcut?.display ?? "단축키 입력"
    }

    private func toggleRecording() {
        if keyMonitor != nil {
            stopRecording()
            return
        }
        guard let window = NSApp.keyWindow else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === window else { return event }
            guard !event.isARepeat else { return nil }
            let shortcut = Shortcut(recording: event)
            if event.keyCode != kVK_Escape || !shortcut.flags.isEmpty { draftShortcut = shortcut }
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        guard let keyMonitor else { return }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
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
            keyLabel = character.isEmpty ? "키 \(event.keyCode)" : character.uppercased()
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
