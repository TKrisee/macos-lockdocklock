import AppKit
import DockGeometry

/// `--self-test`: checks against the real Dock that the guard is what keeps it
/// in place, and that the guard doesn't get in the way of the pointer. Moves
/// the pointer and the Dock around for a few seconds.
@MainActor
enum SelfTest {
    static func run() async -> Bool {
        guard System.hasAccessibilityPermission else { return report("Accessibility permission", false) }
        let layout = System.currentLayout()
        let hosts = layout.displays.filter(layout.canHostDock)
        guard hosts.count >= 2 else { return report("Two displays that can host the Dock", false) }
        guard let home = System.displayHostingDock(in: layout) else { return report("Locate the Dock", false) }
        guard let mouse = SimulatedMouse() else { return report("Simulate a mouse", false) }
        defer { mouse.close() }

        let pointerGuard = PointerGuard()
        guard pointerGuard.start() else { return report("Start the event tap", false) }
        defer { pointerGuard.stop() }
        let mover = DockMover(pointerGuard: pointerGuard)
        let start = mouse.position
        print("Dock starts on \(home.name)")

        var passed = true
        for target in hosts {
            for other in hosts where other != target {
                passed = report("Move Dock to \(target.name)", await mover.moveDock(to: target, in: layout)) && passed

                let isOnOther = { System.displayHostingDock(in: layout) == other }
                pointerGuard.setBarrier(EdgeBarrier(layout: layout, target: target))
                let before = pointerGuard.correctionCount
                let escaped = await push(mouse, against: other, in: layout, until: isOnOther)
                let held = pointerGuard.correctionCount - before
                passed = report("Guard on: Dock stays when pushing on \(other.name) (\(held) pushes held)", !escaped && held > 0) && passed

                let (along, away) = await leaveEdge(mouse, layout.edge)
                passed = report("Guard on: pointer moves freely along (\(along)%) and away from the edge (\(away)%)", along > 95 && away > 95) && passed

                pointerGuard.setBarrier(nil)
                let moved = await push(mouse, against: other, in: layout, until: isOnOther)
                passed = report("Guard off: same push moves the Dock to \(other.name)", moved) && passed
            }
        }
        passed = report("Return Dock to \(home.name)", await mover.moveDock(to: home, in: layout)) && passed
        await mouse.jump(to: start)
        return passed
    }

    /// Pushes against the Dock edge for up to 1.5 seconds.
    private static func push(
        _ mouse: SimulatedMouse, against display: Display, in layout: DisplayLayout, until isDone: () -> Bool
    ) async -> Bool {
        guard let edge = layout.pushPoint(for: display) else { return false }
        let (dx, dy) = outward(layout.edge)
        await mouse.jump(to: CGPoint(x: edge.x - CGFloat(dx) * 60, y: edge.y - CGFloat(dy) * 60))
        return await mouse.move(dx: dx * 10, dy: dy * 10, steps: 180, until: isDone)
    }

    /// From the edge, moves 200 points along it while still pushing, then 200
    /// points away from it. Returns how much of each arrived, in percent.
    private static func leaveEdge(_ mouse: SimulatedMouse, _ edge: DockEdge) async -> (along: Int, away: Int) {
        let (dx, dy) = outward(edge)
        let start = mouse.position
        await mouse.move(dx: dx * 3 + abs(dy) * 10, dy: dy * 3 + abs(dx) * 10, steps: 20)
        let middle = mouse.position
        await mouse.move(dx: -dx * 10, dy: -dy * 10, steps: 20)
        let end = mouse.position
        let along = edge == .bottom ? middle.x - start.x : middle.y - start.y
        let away = edge == .bottom ? middle.y - end.y : abs(end.x - middle.x)
        return (Int(along / 2), Int(away / 2))
    }

    private static func outward(_ edge: DockEdge) -> (Int32, Int32) {
        switch edge {
        case .bottom: (0, 1)
        case .left: (-1, 0)
        case .right: (1, 0)
        }
    }

    @discardableResult
    private static func report(_ step: String, _ ok: Bool) -> Bool {
        print("\(ok ? "PASS" : "FAIL")  \(step)")
        return ok
    }
}
