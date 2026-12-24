import CoreGraphics
import DockGeometry
import Foundation

/// Moves the Dock the only way macOS offers: by pushing the pointer against
/// the Dock edge of the display it should go to.
@MainActor
struct DockMover {
    let pointerGuard: PointerGuard

    /// Returns whether the Dock ended up on `display`.
    func moveDock(to display: Display, in layout: DisplayLayout) async -> Bool {
        pointerGuard.setIgnoresUser(true)
        defer { pointerGuard.setIgnoresUser(false) }
        return await push(against: display, in: layout, marker: PointerGuard.ownEventMarker) {
            System.displayHostingDock(in: layout) == display
        }
    }

    /// Pushes until `isDone` or about 1.5 seconds have passed, then puts the
    /// pointer back. Returns the final value of `isDone`.
    func push(
        against display: Display,
        in layout: DisplayLayout,
        marker: Int64,
        until isDone: () -> Bool
    ) async -> Bool {
        guard let edgePoint = layout.pushPoint(for: display) else { return false }
        let original = CGEvent(source: nil)?.location
        let (dx, dy): (CGFloat, CGFloat) = switch layout.edge {
        case .bottom: (0, 1)
        case .left: (-1, 0)
        case .right: (1, 0)
        }

        // Approach the edge from inside the display, then keep pushing.
        for distance in stride(from: CGFloat(40), through: 0, by: -8) {
            let point = CGPoint(x: edgePoint.x - dx * distance, y: edgePoint.y - dy * distance)
            post(point, dx: dx * 8, dy: dy * 8, marker: marker)
            try? await Task.sleep(for: .milliseconds(8))
        }
        var done = false
        for step in 1...150 where !done {
            post(edgePoint, dx: dx * 10, dy: dy * 10, marker: marker)
            try? await Task.sleep(for: .milliseconds(10))
            if step.isMultiple(of: 5) { done = isDone() }
        }

        if let original {
            post(original, dx: 0, dy: 0, marker: PointerGuard.ownEventMarker)
        }
        return done
    }

    private func post(_ point: CGPoint, dx: CGFloat, dy: CGFloat, marker: Int64) {
        guard let event = CGEvent(
            mouseEventSource: CGEventSource(stateID: .hidSystemState),
            mouseType: .mouseMoved,
            mouseCursorPosition: point,
            mouseButton: .left
        ) else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        event.post(tap: .cghidEventTap)
    }
}
