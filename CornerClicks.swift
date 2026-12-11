import CoreGraphics
import Foundation

final class CornerClicks {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var startedAt = Double.infinity
    private var replacedClick: Int64?
    private var isFiltering = false
    private let perform: (Gesture) -> Bool

    init(perform: @escaping (Gesture) -> Bool) { self.perform = perform }

    func start(at time: TimeInterval, replacingClicks: Bool) -> Bool {
        startedAt = time
        if tap != nil {
            if !replacingClicks || isFiltering { return true }
            detach()
        }
        let mask = [CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged]
            .reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: replacingClicks ? .defaultTap : .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                return Unmanaged<CornerClicks>.fromOpaque(info).takeUnretainedValue().receive(type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else { return false }

        self.tap = tap
        self.source = source
        isFiltering = replacingClicks
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        startedAt = .infinity
        if replacedClick == nil { detach() }
    }

    private func detach() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        isFiltering = false
    }

    private func receive(_ type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let unchanged = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            replacedClick = nil
            if startedAt.isInfinite { detach() }
            else if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return unchanged
        }

        let click = event.getIntegerValueField(.mouseEventNumber)
        if type == .leftMouseUp && replacedClick == click {
            replacedClick = nil
            if startedAt.isInfinite { detach() }
            return nil
        }
        if type == .leftMouseDragged && replacedClick != nil { return nil }

        guard type == .leftMouseDown, replacedClick == nil,
              event.getIntegerValueField(.eventSourceUnixProcessID) == 0,
              let frame = LatestTouchFrame.shared.snapshot(),
              let corner = Corner.atClick(frame: frame, time: ProcessInfo.processInfo.systemUptime, startedAt: startedAt) else { return unchanged }

        let handled = perform(.corner(corner))
        guard handled, isFiltering else { return unchanged }

        replacedClick = click
        return nil
    }

    deinit { detach() }
}
