import CoreGraphics
import Foundation

struct Contact {
    let id: Int32
    let x: Double
    let y: Double
}

struct TouchFrame {
    let time: TimeInterval
    let contacts: [Contact]
}

enum Corner: String, CaseIterable, Codable {
    case topLeft, topRight, bottomLeft, bottomRight

    var label: String {
        switch self {
        case .topLeft: return "왼쪽 위 클릭"
        case .topRight: return "오른쪽 위 클릭"
        case .bottomLeft: return "왼쪽 아래 클릭"
        case .bottomRight: return "오른쪽 아래 클릭"
        }
    }

    static func atClick(frame: TouchFrame, time: TimeInterval, startedAt: TimeInterval) -> Corner? {
        let age = time - frame.time
        guard frame.time >= startedAt, (0...0.065).contains(age),
              frame.contacts.count == 1, let touch = frame.contacts.first else { return nil }
        switch (touch.x, touch.y) {
        case (0...0.15, 0.82...1): return .topLeft
        case (0.85...1, 0.82...1): return .topRight
        case (0...0.15, 0...0.18): return .bottomLeft
        case (0.85...1, 0...0.18): return .bottomRight
        default: return nil
        }
    }
}

enum Gesture: Hashable, Codable {
    case threeLeft, threeRight, threeDown, fourDown
    case corner(Corner)

    static let swipes: [Gesture] = [.threeDown, .fourDown, .threeLeft, .threeRight]
    static let available = swipes + Corner.allCases.map(Gesture.corner)

    var label: String {
        switch self {
        case .threeLeft: return "세 손가락 왼쪽"
        case .threeRight: return "세 손가락 오른쪽"
        case .threeDown: return "세 손가락 아래"
        case .fourDown: return "네 손가락 아래"
        case .corner(let corner): return corner.label
        }
    }
}

struct SwipeRecognizer {
    private var baseline: [Contact] = []
    private var maximumCount = 0
    private var lastFrameTime = -Double.infinity
    private var didFire = false

    mutating func receive(_ frame: TouchFrame) -> Gesture? {
        if frame.contacts.isEmpty || frame.time - lastFrameTime > 0.18 {
            self = SwipeRecognizer()
        }
        lastFrameTime = frame.time

        let count = frame.contacts.count
        if count > maximumCount {
            maximumCount = count
            baseline = frame.contacts
        }
        guard !didFire, count == maximumCount, count == 3 || count == 4 else { return nil }

        var movement: [(x: Double, y: Double)] = []
        for touch in frame.contacts {
            guard let start = baseline.first(where: { $0.id == touch.id }) else {
                baseline = frame.contacts
                return nil
            }
            movement.append((touch.x - start.x, touch.y - start.y))
        }

        // Every finger needs to travel in the same direction to rule out pinches and resting fingers.
        let swipe: Gesture
        if count == 3 && movement.allSatisfy({ $0.x < -0.075 && abs($0.y) < -$0.x * 0.65 }) {
            swipe = .threeLeft
        } else if count == 3 && movement.allSatisfy({ $0.x > 0.075 && abs($0.y) < $0.x * 0.65 }) {
            swipe = .threeRight
        } else if movement.allSatisfy({ $0.y < -0.09 && abs($0.x) < -$0.y * 0.65 }) {
            swipe = count == 3 ? .threeDown : .fourDown
        } else {
            return nil
        }

        didFire = true
        return swipe
    }
}

struct Shortcut: Equatable, Codable {
    let key: CGKeyCode
    private let modifiers: UInt64
    let display: String

    var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }

    init(key: CGKeyCode, flags: CGEventFlags, keyLabel: String) {
        self.key = key
        modifiers = flags.rawValue
        let symbols: [(CGEventFlags, String)] = [
            (.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘"),
        ]
        display = symbols.reduce("") { text, modifier in
            flags.contains(modifier.0) ? text + modifier.1 : text
        } + keyLabel
    }

    func send() -> Bool {
        guard CGPreflightPostEventAccess(),
              let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return false }
        down.flags = flags
        up.flags = flags
        // A session event also reaches macOS shortcuts, such as Shift-Command-5.
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
        return true
    }
}
