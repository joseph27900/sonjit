import Foundation

private typealias ContactCallback = @convention(c) (UnsafeRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
private typealias BuiltInCheck = @convention(c) (UnsafeRawPointer) -> Bool
private typealias Register = @convention(c) (UnsafeRawPointer, ContactCallback) -> Void
private typealias Start = @convention(c) (UnsafeRawPointer, Int32) -> Int32
private typealias Stop = @convention(c) (UnsafeRawPointer) -> Int32

// Resolve swipes on the device thread. Only a recognized swipe needs a main-queue job.
private let onContacts: ContactCallback = { _, raw, count, _, _ in
    let time = ProcessInfo.processInfo.systemUptime
    var frame = TouchFrame(time: time)
    if let raw, (1...32).contains(count) {
        for index in 0..<Int(count) {
            // Offsets in the Apple Silicon 96-byte MultitouchSupport contact ABI.
            let contact = raw.advanced(by: index * 96)
            let state = contact.load(fromByteOffset: 20, as: Int32.self)
            guard state == 3 || state == 4 else { continue }
            let id = contact.load(fromByteOffset: 16, as: Int32.self)
            let x = Double(contact.load(fromByteOffset: 32, as: Float.self))
            let y = Double(contact.load(fromByteOffset: 36, as: Float.self))
            guard (0...1).contains(x), (0...1).contains(y) else { continue }
            frame.append(Contact(id: id, x: x, y: y))
            if frame.count > 4 { break }
        }
    }
    if let gesture = TouchProcessor.shared.receive(frame) {
        DispatchQueue.main.async { appController.receive(gesture, at: time) }
    }
    // Zero passes the contact frame through to the system recognizer.
    return 0
}

final class Trackpad {
    private let library: UnsafeMutableRawPointer
    private let devices: CFArray
    private let device: UnsafeRawPointer
    private let register: Register
    private let unregister: Register
    private let startDevice: Start
    private let stopDevice: Stop
    private var running = false

    init?() {
        let framework = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let library = dlopen(framework, RTLD_NOW | RTLD_LOCAL) else { return nil }
        var initialized = false
        defer { if !initialized { dlclose(library) } }
        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            dlsym(library, name).map { unsafeBitCast($0, to: type) }
        }
        guard let list = symbol("MTDeviceCreateList", as: CreateList.self),
              let isBuiltIn = symbol("MTDeviceIsBuiltIn", as: BuiltInCheck.self),
              let register = symbol("MTRegisterContactFrameCallback", as: Register.self),
              let unregister = symbol("MTUnregisterContactFrameCallback", as: Register.self),
              let startDevice = symbol("MTDeviceStart", as: Start.self),
              let stopDevice = symbol("MTDeviceStop", as: Stop.self),
              let devices = list()?.takeRetainedValue(),
              let device = (0..<CFArrayGetCount(devices)).lazy
                .compactMap({ CFArrayGetValueAtIndex(devices, $0) }).first(where: isBuiltIn) else { return nil }
        self.library = library
        self.devices = devices
        self.device = device
        self.register = register
        self.unregister = unregister
        self.startDevice = startDevice
        self.stopDevice = stopDevice
        initialized = true
    }

    func start() -> Bool {
        if running { return true }
        register(device, onContacts)
        running = startDevice(device, 0) == 0
        if !running { unregister(device, onContacts) }
        return running
    }

    func stop() {
        guard running else { return }
        running = false
        _ = stopDevice(device)
        unregister(device, onContacts)
    }

    deinit {
        stop()
        dlclose(library)
    }
}
