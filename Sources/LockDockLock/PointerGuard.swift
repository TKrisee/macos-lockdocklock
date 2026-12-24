import CoreGraphics
import DockGeometry
import Foundation
import os

/// An event tap that enforces an `EdgeBarrier` on pointer movement.
///
/// The tap sits in the path of every mouse movement, so it runs on its own
/// high-priority thread: a busy main thread must never make the pointer lag.
final class PointerGuard: @unchecked Sendable {
    /// Marks events posted by `DockMover` so the guard lets them through.
    static let ownEventMarker: Int64 = 0x4C44_4C4B

    private struct State {
        var tap: CFMachPort?
        var barrier: EdgeBarrier?
        var ignoresUser = false
        var corrections = 0
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    /// Written by the tap's thread before `start` returns, then only used by `stop`.
    private var runLoop: CFRunLoop?

    private var tap: CFMachPort? {
        get { state.withLockUnchecked { $0.tap } }
        set { state.withLockUnchecked { $0.tap = newValue } }
    }

    /// How often the pointer was held back; used by the self-test.
    var correctionCount: Int { state.withLock { $0.corrections } }

    func setBarrier(_ barrier: EdgeBarrier?) {
        state.withLock { $0.barrier = barrier }
    }

    /// While true, the user's own pointer movement is dropped.
    func setIgnoresUser(_ ignores: Bool) {
        state.withLock { $0.ignoresUser = ignores }
    }

    /// Returns false if the system refuses the tap (no Accessibility permission).
    func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                let pointerGuard = Unmanaged<PointerGuard>.fromOpaque(context!).takeUnretainedValue()
                return pointerGuard.handle(type, event) ? Unmanaged.passUnretained(event) : nil
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        tap = port

        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "PointerGuard"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return true
    }

    func stop() {
        guard let port = tap else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        if let runLoop { CFRunLoopStop(runLoop) }
        tap = nil
        runLoop = nil
    }

    /// Returns false to drop the event.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.ownEventMarker { return true }

        let location = event.location
        let (ignore, corrected) = state.withLock { state -> (Bool, CGPoint?) in
            if state.ignoresUser { return (true, nil) }
            let corrected = state.barrier?.correction(for: location)
            if corrected != nil { state.corrections += 1 }
            return (false, corrected)
        }
        if ignore { return false }
        guard let corrected else { return true }

        // Applications see the event's location, but the pointer itself has
        // already moved, so both need correcting.
        event.location = corrected
        event.setIntegerValueField(.mouseEventDeltaX, value: 0)
        event.setIntegerValueField(.mouseEventDeltaY, value: 0)
        CGWarpMouseCursorPosition(corrected)
        // Without this, macOS ignores the mouse for 0.25s after a warp.
        CGAssociateMouseAndMouseCursorPosition(1)
        return true
    }
}
