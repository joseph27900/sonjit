import SwiftUI

struct SonjitTheme {
    let scheme: ColorScheme
    var dark: Bool { scheme == .dark }
    var mint: Color { Color(red: 0.57, green: 0.95, blue: 0.81) }
    var accent: Color { dark ? mint : Color(red: 0.02, green: 0.42, blue: 0.35) }
    var canvas: Color { dark ? Color(red: 0.070, green: 0.088, blue: 0.091) : Color(red: 0.976, green: 0.981, blue: 0.980) }
    var sidebar: Color { dark ? Color(red: 0.096, green: 0.12, blue: 0.122) : Color(red: 0.922, green: 0.943, blue: 0.939) }
    var card: Color { dark ? Color(red: 0.106, green: 0.128, blue: 0.13) : Color.white }
    var edge: Color { Color.primary.opacity(dark ? 0.085 : 0.095) }
    var selected: Color { accent.opacity(dark ? 0.12 : 0.11) }
}

extension Gesture {
    var symbol: String {
        switch self {
        case .threeLeft: return "arrow.left"
        case .threeRight: return "arrow.right"
        case .threeDown, .fourDown: return "arrow.down"
        case .corner(.topLeft): return "arrow.up.left"
        case .corner(.topRight): return "arrow.up.right"
        case .corner(.bottomLeft): return "arrow.down.left"
        case .corner(.bottomRight): return "arrow.down.right"
        }
    }
}

struct GestureGlyph: View {
    let gesture: Gesture
    var body: some View {
        Group {
            if case .corner(let corner) = gesture {
                ZStack {
                    RoundedRectangle(cornerRadius: 3).stroke(lineWidth: 1.25).frame(width: 19, height: 14)
                    RoundedRectangle(cornerRadius: 1)
                        .frame(width: 6, height: 5)
                        .offset(x: corner == .topRight || corner == .bottomRight ? 5 : -5,
                                y: corner == .bottomLeft || corner == .bottomRight ? 3 : -3)
                }
            } else {
                Image(systemName: gesture.symbol).font(.system(size: 15, weight: .semibold))
            }
        }
        .frame(width: 23, height: 22)
        .accessibilityHidden(true)
    }
}

struct Keycap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(minWidth: 40, minHeight: 24)
            .background(Color.primary.opacity(0.057), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.10)))
            .fixedSize()
    }
}

struct TrackpadIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let gesture: Gesture?
    private let mint = Color(red: 0.60, green: 1.00, blue: 0.85)
    private let corners: [Corner] = [.topLeft, .topRight, .bottomLeft, .bottomRight]

    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [Color.white.opacity(0.12), Color.black.opacity(0.12)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(Color.white.opacity(0.39), lineWidth: 1.2)
                shape.inset(by: 4).strokeBorder(Color.white.opacity(0.08))
                ForEach(corners, id: \.self) { corner in
                    let on = gesture == .corner(corner)
                    let right = corner == .topRight || corner == .bottomRight
                    let bottom = corner == .bottomLeft || corner == .bottomRight
                    RoundedRectangle(cornerRadius: 5)
                        .fill(on ? mint : Color.white.opacity(0.055))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(mint.opacity(on ? 1 : 0.21)))
                        .frame(width: geo.size.width * 0.13, height: geo.size.height * 0.16)
                        .shadow(color: mint.opacity(on ? 0.48 : 0), radius: 7)
                        .position(x: geo.size.width * (right ? 0.88 : 0.12), y: geo.size.height * (bottom ? 0.82 : 0.18))
                }
                if let gesture {
                    if case .corner = gesture {
                        Image(systemName: gesture.symbol).font(.system(size: 24, weight: .medium))
                    } else {
                        VStack(spacing: 7) {
                            HStack(spacing: 5) {
                                ForEach(0..<(gesture == .fourDown ? 4 : 3), id: \.self) { _ in
                                    Capsule().frame(width: 5, height: geo.size.height * 0.23)
                                }
                            }
                            Image(systemName: gesture.symbol).font(.system(size: 18, weight: .semibold))
                        }
                        .shadow(color: mint.opacity(0.25), radius: 7)
                    }
                } else {
                    Image(systemName: "hand.tap").font(.title)
                }
            }
            .foregroundStyle(mint)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: gesture)
        }
        .accessibilityHidden(true)
    }
}

struct GestureBanner: View {
    let ui: AppLanguage
    let overline: String
    let gesture: Gesture?
    let caption: String
    let shortcut: String?
    var large = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: large ? 14 : 8) {
                Text(overline)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(red: 0.58, green: 0.94, blue: 0.82))
                    .lineLimit(1)
                Text(ui[gesture?.label ?? .waiting])
                    .font(.system(size: large ? 23 : 20, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
                HStack(spacing: 8) {
                    if let shortcut { Keycap(text: shortcut) }
                    Text(caption).font(.callout).foregroundStyle(Color.white.opacity(0.78)).lineLimit(2)
                }
                .frame(minHeight: 24)
            }
            Spacer(minLength: 0)
            TrackpadIllustration(gesture: gesture)
                .frame(width: large ? 222 : 176, height: large ? 129 : 97)
                .padding(.trailing, 3)
        }
        .padding(.horizontal, 23)
        .padding(.vertical, large ? 28 : 16)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.074, green: 0.23, blue: 0.221), Color(red: 0.033, green: 0.117, blue: 0.14)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.mint.opacity(0.16), .clear], center: UnitPoint(x: 0.82, y: 0.35),
                               startRadius: 2, endRadius: 165)
                Canvas { context, size in
                    for x in stride(from: size.width - 6, through: size.width * 0.42, by: -13) {
                        for y in stride(from: 6.0, to: size.height, by: 13) {
                            let alpha = max(0, (x / size.width - 0.42) * 0.29)
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.25, height: 1.25)), with: .color(.white.opacity(alpha)))
                        }
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.11)))
    }
}
