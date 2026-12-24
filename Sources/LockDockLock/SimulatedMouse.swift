import CoreGraphics
import IOKit.hidsystem

/// Moves the pointer by relative steps through the HID system, like a real
/// mouse. Unlike posted `CGEvent`s, which carry an absolute position, this also
/// shows when something holds the pointer back. Only used by the self-test.
@MainActor
final class SimulatedMouse {
    private var connection: io_connect_t = 0

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection) == KERN_SUCCESS
        else { return nil }
    }

    func close() {
        IOServiceClose(connection)
    }

    var position: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    func jump(to point: CGPoint) async {
        CGWarpMouseCursorPosition(point)
        // macOS ignores the mouse for 0.25s after this.
        try? await Task.sleep(for: .milliseconds(400))
    }

    /// Moves in 8 ms steps, or until `isDone`, and returns whether it was.
    @discardableResult
    func move(dx: Int32, dy: Int32, steps: Int, until isDone: () -> Bool = { false }) async -> Bool {
        for step in 1...steps {
            var data = NXEventData()
            data.mouseMove.dx = dx
            data.mouseMove.dy = dy
            IOHIDPostEvent(
                connection, UInt32(NX_MOUSEMOVED), IOGPoint(x: 0, y: 0), &data,
                UInt32(kNXEventDataVersion), 0, UInt32(kIOHIDSetRelativeCursorPosition)
            )
            try? await Task.sleep(for: .milliseconds(8))
            if step.isMultiple(of: 10), isDone() { return true }
        }
        return isDone()
    }
}
