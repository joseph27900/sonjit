import Foundation

// The same state is read by the click monitor and updated by the touch callback.
func checkInput() {
    let input = TouchProcessor()
    func touch(_ t: Double, _ count: Int, dx: Double = 0, dy: Double = 0) -> TouchFrame {
        var frame = TouchFrame(time: t)
        for index in 0..<count {
            frame.append(Contact(id: Int32(index), x: 0.25 + Double(index) * 0.08 + dx, y: 0.65 + dy))
        }
        return frame
    }
    func corner(_ t: Double) -> TouchFrame {
        TouchFrame(time: t, contacts: [Contact(id: 0, x: 0.95, y: 0.1)])
    }

    precondition(input.receive(corner(1)) == nil && input.snapshot() == nil)
    input.reset(at: 2)
    precondition(input.receive(corner(1.99)) == nil && input.snapshot() == nil)
    precondition(input.receive(corner(2.01)) == nil)
    let single = input.snapshot()!
    precondition(Corner.atClick(frame: single, time: 2.04, startedAt: 2) == .bottomRight)
    precondition(Corner.atClick(frame: single, time: 2.08, startedAt: 2) == nil)
    precondition(input.receive(touch(2.02, 2)) == nil && input.snapshot() == nil)
    precondition(input.receive(corner(2.03)) == nil)
    precondition(input.receive(touch(2.04, 0)) == nil && input.snapshot() == nil)

    precondition(input.receive(touch(3, 3)) == nil)
    precondition(input.receive(touch(3.01, 4)) == nil)
    precondition(input.receive(touch(3.02, 3, dy: -0.2)) == nil)
    precondition(input.receive(touch(3.03, 4, dy: -0.2)) == .fourDown)
    precondition(input.receive(touch(3.04, 4, dy: -0.3)) == nil)
    precondition(input.receive(touch(3.05, 0)) == nil)
    precondition(input.receive(touch(3.06, 3)) == nil)
    precondition(input.receive(touch(3.07, 5)) == nil)
    precondition(input.receive(touch(3.08, 3, dy: -0.2)) == nil)
    precondition(input.receive(touch(3.09, 4, dy: -0.3)) == nil)
    precondition(input.receive(touch(3.4, 3)) == nil)
    precondition(input.receive(touch(3.43, 3, dx: 0.2, dy: -0.2)) == nil)
    precondition(input.receive(touch(3.46, 3, dx: 0.2)) == .threeRight)
    precondition(input.receive(touch(3.47, 0)) == nil)

    // A mode transition cannot reuse a previous swipe's baseline or corner.
    precondition(input.receive(touch(4, 3)) == nil)
    input.reset(at: 4.01)
    precondition(input.receive(touch(4.02, 3, dy: -0.12)) == nil)
    precondition(input.receive(touch(4.04, 3, dy: -0.25)) == .threeDown)
    precondition(input.receive(corner(4.06)) == nil)
    input.reset()
    precondition(input.snapshot() == nil)
    precondition(input.receive(touch(4.07, 3)) == nil)
    precondition(input.receive(touch(4.09, 3, dx: -0.2)) == nil)

    input.reset(at: 5)
    var recognized = 0
    for i in 0..<12_000 {
        let pos = i % 100
        let fingers = pos < 65 ? 1 : pos < 85 ? 2 : pos == 99 ? 0 : 3
        let frame = touch(5 + Double(i) / 120, fingers, dx: pos >= 90 ? -0.15 : 0)
        if let gesture = input.receive(frame) {
            precondition(gesture == .threeLeft && pos == 90)
            recognized += 1
        }
    }
    precondition(recognized == 120)
    print("PASS touch stream, corner invalidation, extra fingers, timeouts, mode transitions and repeat suppression")
}
