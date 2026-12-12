import CoreGraphics
import Foundation

struct Contact {
    let id: Int32
    let x: Double
    let y: Double
}

// The recognizer only needs four positions. A fifth touch blocks a swipe
// until all fingers lift, even when that extra touch is the first to leave.
struct TouchFrame {
    let time: TimeInterval
    private var points = InlineArray<4, Contact>(repeating: Contact(id: 0, x: 0, y: 0))
    private(set) var count = 0

    init(time: TimeInterval, contacts: [Contact] = []) {
        self.time = time
        for point in contacts { append(point) }
    }

    mutating func append(_ contact: Contact) {
        if count < points.count { points[count] = contact }
        count += 1
    }

    subscript(index: Int) -> Contact { points[index] }

    func contact(withID id: Int32) -> Contact? {
        for i in 0..<min(count, points.count) where points[i].id == id { return points[i] }
        return nil
    }
}

enum Corner: String, CaseIterable, Codable {
    case topLeft, topRight, bottomLeft, bottomRight

    var label: AppText {
        switch self {
        case .topLeft: return .topLeft
        case .topRight: return .topRight
        case .bottomLeft: return .bottomLeft
        case .bottomRight: return .bottomRight
        }
    }

    static func atClick(frame: TouchFrame, time: TimeInterval, startedAt: TimeInterval) -> Corner? {
        let age = time - frame.time
        guard frame.time >= startedAt, (0...0.065).contains(age),
              frame.count == 1 else { return nil }
        let touch = frame[0]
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

    var label: AppText {
        switch self {
        case .threeLeft: return .threeLeft
        case .threeRight: return .threeRight
        case .threeDown: return .threeDown
        case .fourDown: return .fourDown
        case .corner(let corner): return corner.label
        }
    }
}

struct SwipeRecognizer {
    private var baseline = TouchFrame(time: 0)
    private var lastFrameTime = -Double.infinity
    private var didFire = false

    mutating func receive(_ frame: TouchFrame) -> Gesture? {
        let count = frame.count
        if count == 0 || frame.time - lastFrameTime > 0.18 {
            self = SwipeRecognizer()
        }
        lastFrameTime = frame.time
        guard count >= 3, !didFire else { return nil }
        if count > baseline.count {
            baseline = frame
            return nil
        }
        guard count == baseline.count, count <= 4 else { return nil }

        var left = count == 3
        var right = count == 3
        var down = true
        // Check every ID even when one finger disagrees. A changed ID resets the baseline.
        for i in 0..<count {
            let point = frame[i]
            guard let start = baseline.contact(withID: point.id) else {
                baseline = frame
                return nil
            }
            let dx = point.x - start.x
            let dy = point.y - start.y
            left = left && dx < -0.075 && abs(dy) < -dx * 0.65
            right = right && dx > 0.075 && abs(dy) < dx * 0.65
            down = down && dy < -0.09 && abs(dx) < -dy * 0.65
        }
        guard left || right || down else { return nil }
        didFire = true
        if left { return .threeLeft }
        if right { return .threeRight }
        return count == 3 ? .threeDown : .fourDown
    }
}

// Synchronize the device callback, mode changes and the main-thread click monitor.
// Never call AppKit or enqueue work while holding this lock.
final class TouchProcessor {
    static let shared = TouchProcessor()
    private let lock = NSLock()
    private var startedAt = Double.infinity
    private var latest: TouchFrame?
    private var recognizer = SwipeRecognizer()

    func reset(at start: TimeInterval = .infinity) {
        lock.withLock {
            startedAt = start
            latest = nil
            recognizer = SwipeRecognizer()
        }
    }

    func receive(_ frame: TouchFrame) -> Gesture? {
        lock.withLock {
            guard frame.time >= startedAt else { return nil }
            latest = frame.count == 1 ? frame : nil
            return recognizer.receive(frame)
        }
    }

    func snapshot() -> TouchFrame? {
        lock.withLock { latest }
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
