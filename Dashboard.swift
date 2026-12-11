import AppKit
import SwiftUI

enum GestureMode: Equatable {
    case off, preview, active

    var title: String {
        switch self {
        case .off: return "꺼짐"
        case .preview: return "인식 테스트 중"
        case .active: return "단축키 켜짐"
        }
    }
}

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

    var description: String {
        switch self {
        case .inputMonitoring: return "다른 앱에서도 모서리 클릭을 감지해요."
        case .postEvents: return "사용 중인 앱에 단축키를 보내요."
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

struct GestureDetection {
    let gesture: Gesture
    let shortcut: String?
    let sent: Bool
}

final class DashboardState: ObservableObject {
    @Published var mode = GestureMode.off
    @Published var inputGranted = false
    @Published var postGranted = false
    @Published var cornerMonitorReady = false
    @Published var detection: GestureDetection?
    @Published var notice: String?
}

struct Dashboard: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var state: DashboardState
    @ObservedObject var bindings: GestureBindings
    @State private var showEditor = false
    var icon: NSImage? = Bundle.main.image(forResource: NSImage.Name("AppIcon"))
    let startPreview: () -> Void
    let enable: () -> Void
    let disable: () -> Void
    let requestPermission: (GesturePermission) -> Void
    let openSettings: (GesturePermission) -> Void
    let refreshPermissions: () -> Void

    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { dark ? Color(red: 0.60, green: 0.89, blue: 0.81) : Color(red: 0.06, green: 0.37, blue: 0.32) }
    private var canvas: Color { dark ? Color(red: 0.082, green: 0.105, blue: 0.108) : Color(red: 0.95, green: 0.968, blue: 0.96) }
    private var panel: Color { dark ? Color(red: 0.113, green: 0.140, blue: 0.143) : Color(red: 0.99, green: 0.995, blue: 0.99) }
    private var rule: Color { dark ? .white.opacity(0.10) : Color(red: 0.09, green: 0.28, blue: 0.23).opacity(0.14) }
    private var warning: Color { dark ? Color(red: 1.0, green: 0.75, blue: 0.42) : Color(red: 0.53, green: 0.32, blue: 0.08) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                header
                testPanel
                if let notice = state.notice { noticeRow(notice) }
                HStack(alignment: .top, spacing: 15) {
                    permissionsPanel.frame(maxWidth: .infinity)
                    bindingsPanel.frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 29)
            .padding(.vertical, 24)
            .frame(maxWidth: 945)
            .frame(maxWidth: .infinity)
        }
        .background(canvas)
        .frame(minWidth: 670, minHeight: 510)
        .tint(accent)
        .sheet(isPresented: $showEditor) { AppGestureEditor(bindings: bindings).tint(accent) }
    }

    private var header: some View {
        HStack(spacing: 11) {
            if let icon {
                Image(nsImage: icon)
                    .resizable().interpolation(.high)
                    .frame(width: 43, height: 43)
                    .accessibilityHidden(true)
            }
            Text("손짓")
                .font(.system(size: 28, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Label(state.mode.title, systemImage: state.mode == .off ? "circle" : "circle.inset.filled")
                .font(.callout.weight(.medium))
                .foregroundStyle(state.mode == .off ? Color.secondary : accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(state.mode == .off ? panel : accent.opacity(0.09), in: Capsule())
                .overlay(Capsule().strokeBorder(rule))
                .accessibilityLabel("현재 모드 \(state.mode.title)")
        }
    }

    private var testPanel: some View {
        HStack(alignment: .center, spacing: 21) {
            VStack(alignment: .leading, spacing: 13) {
                Text("제스처 테스트")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: 6) {
                    if let detection = state.detection {
                        HStack(spacing: 8) {
                            Text(detection.gesture.label).font(.title2.weight(.semibold))
                            if let shortcut = detection.shortcut { keycap(shortcut, prominent: true) }
                        }
                    } else {
                        Text(state.mode == .off ? "제스처를 시험해보세요" : "제스처를 기다리는 중")
                            .font(.title2.weight(.semibold))
                    }
                    Text(testHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)

                testControls
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TrackpadIllustration(gesture: state.detection?.gesture)
                .frame(width: 254, height: 146)
                .accessibilityHidden(true)
        }
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 17)
                .fill(LinearGradient(colors: [panel, accent.opacity(dark ? 0.09 : 0.075)], startPoint: .leading, endPoint: .trailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(rule))
    }

    private var testHint: String {
        switch state.mode {
        case .off:
            return "손가락을 아래로 쓸거나 트랙패드 모서리를 눌러보세요."
        case .preview:
            if state.detection == nil && !state.cornerMonitorReady {
                return "모서리 테스트는 이 창 위에 포인터를 두고 해보세요."
            }
            return "인식만 확인하며 단축키를 보내지 않아요."
        case .active:
            if let detection = state.detection {
                if detection.sent { return "단축키를 보냈어요." }
                if detection.shortcut == nil { return "현재 앱에 배정된 단축키가 없어요." }
            }
            return "다른 앱을 앞에 열고 단축키를 확인하세요."
        }
    }

    @ViewBuilder
    private var testControls: some View {
        HStack(spacing: 8) {
            switch state.mode {
            case .off:
                Button("인식 테스트", action: startPreview).buttonStyle(.borderedProminent)
                Button("단축키 켜기", action: enable).buttonStyle(.bordered)
            case .preview:
                Button("단축키 켜기", action: enable).buttonStyle(.borderedProminent)
                Button("테스트 종료", action: disable).buttonStyle(.bordered)
            case .active:
                Button("인식 테스트", action: startPreview).buttonStyle(.bordered)
                Button("단축키 끄기", action: disable).buttonStyle(.bordered)
            }
        }
        .controlSize(.regular)
    }

    private var permissionsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                sectionHeading("권한")
                Spacer()
                Button(action: refreshPermissions) {
                    Label("권한 상태 새로고침", systemImage: "arrow.clockwise")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("권한 상태 새로고침")
                .accessibilityLabel("권한 상태 새로고침")
            }
            .padding(.bottom, 6)
            permissionRow(.inputMonitoring, granted: state.inputGranted, optional: state.postGranted)
            Rectangle().fill(rule).frame(height: 1)
            permissionRow(.postEvents, granted: state.postGranted)
        }
        .padding(15)
        .background(panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(rule))
    }

    private func permissionRow(_ permission: GesturePermission, granted: Bool, optional: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: permission.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 28, height: 28)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(permission.title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Text(granted ? "허용됨" : optional ? "선택 사항" : "설정 필요")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(granted ? accent : optional ? Color.secondary : warning)
                }
                Text(permission.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !granted {
                    HStack(spacing: 8) {
                        Button("권한 요청") { requestPermission(permission) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("\(permission.title) 권한 요청")
                        Button(action: { openSettings(permission) }) {
                            Label("설정 열기", systemImage: "arrow.up.right")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(permission.title) 설정 열기")
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 10)
    }

    private var bindingsPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionHeading("전역 단축키").padding(.bottom, 8)
            ForEach(Gesture.available, id: \.self) { gesture in
                if let shortcut = GestureBindings.global[gesture] {
                    HStack {
                        Text(gesture.label).font(.subheadline)
                        Spacer(minLength: 6)
                        keycap(shortcut.display)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Rectangle().fill(rule).frame(height: 1).padding(.vertical, 9)
            HStack {
                Button { showEditor = true } label: {
                    Label("앱별 제스처 설정", systemImage: "square.grid.2x2")
                }
                .buttonStyle(.bordered)
                Spacer()
                Text("앱 \(bindings.profiles.count)개").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(15)
        .background(panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(rule))
    }

    private func noticeRow(_ text: String) -> some View {
        Label(text, systemImage: "info.circle")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(rule))
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.headline).accessibilityAddTraits(.isHeader)
    }

    private func keycap(_ title: String, prominent: Bool = false) -> some View {
        Text(title)
            .font(.system(prominent ? .callout : .caption, design: .monospaced).weight(.semibold))
            .foregroundStyle(prominent ? accent : Color.primary)
            .padding(.horizontal, prominent ? 8 : 6)
            .padding(.vertical, prominent ? 4 : 2)
            .background(prominent ? accent.opacity(0.12) : canvas, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(rule))
            .fixedSize()
    }
}

private struct TrackpadIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let gesture: Gesture?
    private let mint = Color(red: 0.63, green: 0.95, blue: 0.82)

    var body: some View {
        GeometryReader { geometry in
            let shape = RoundedRectangle(cornerRadius: 17)
            ZStack {
                shape.fill(LinearGradient(colors: [Color(red: 0.09, green: 0.21, blue: 0.22), Color(red: 0.04, green: 0.10, blue: 0.11)], startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(.white.opacity(0.17), lineWidth: 1)
                shape.inset(by: 5).stroke(.white.opacity(0.06), lineWidth: 1)

                ForEach(Corner.allCases, id: \.self) { corner in
                    let selected = gesture == .corner(corner)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selected ? mint.opacity(0.27) : .white.opacity(0.055))
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(selected ? mint : .white.opacity(0.09), lineWidth: selected ? 1.5 : 1))
                        .frame(width: 31, height: 24)
                        .position(markerPosition(corner, in: geometry.size))
                }

                if let swipeSymbol {
                    VStack(spacing: 7) {
                        HStack(spacing: 5) {
                            ForEach(0..<(gesture == .fourDown ? 4 : 3), id: \.self) { _ in
                                Capsule().fill(mint).frame(width: 5, height: 17)
                            }
                        }
                        Image(systemName: swipeSymbol).font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(mint)
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: gesture)
        }
    }

    private var swipeSymbol: String? {
        switch gesture {
        case .threeLeft: return "arrow.left"
        case .threeRight: return "arrow.right"
        case .threeDown, .fourDown: return "arrow.down"
        default: return nil
        }
    }

    private func markerPosition(_ corner: Corner, in size: CGSize) -> CGPoint {
        let right = corner == .topRight || corner == .bottomRight
        let bottom = corner == .bottomLeft || corner == .bottomRight
        return CGPoint(x: right ? size.width - 26 : 26, y: bottom ? size.height - 22 : 22)
    }
}
