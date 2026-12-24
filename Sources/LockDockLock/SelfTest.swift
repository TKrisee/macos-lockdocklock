import AppKit
import DockGeometry

/// `--self-test`: checks against the real Dock that the guard is what keeps it
/// in place. Moves the pointer and the Dock around for a few seconds.
@MainActor
enum SelfTest {
    static func run() async -> Bool {
        guard System.hasAccessibilityPermission else { return report("Accessibility permission", false) }
        let layout = System.currentLayout()
        let hosts = layout.displays.filter(layout.canHostDock)
        guard hosts.count >= 2 else { return report("Two displays that can host the Dock", false) }
        guard let home = System.displayHostingDock(in: layout) else { return report("Locate the Dock", false) }

        let pointerGuard = PointerGuard()
        guard pointerGuard.start() else { return report("Start the event tap", false) }
        defer { pointerGuard.stop() }
        let mover = DockMover(pointerGuard: pointerGuard)
        print("Dock starts on \(home.name)")

        var passed = true
        for target in hosts {
            for other in hosts where other != target {
                passed = report("Move Dock to \(target.name)", await mover.moveDock(to: target, in: layout)) && passed

                let isOnOther = { System.displayHostingDock(in: layout) == other }
                pointerGuard.setBarrier(EdgeBarrier(layout: layout, target: target))
                let before = pointerGuard.correctionCount
                let escaped = await mover.push(against: other, in: layout, marker: 0, until: isOnOther)
                let held = pointerGuard.correctionCount - before
                passed = report("Guard on: Dock stays when pushing on \(other.name) (\(held) pushes held)", !escaped && held > 0) && passed

                pointerGuard.setBarrier(nil)
                let moved = await mover.push(against: other, in: layout, marker: 0, until: isOnOther)
                passed = report("Guard off: same push moves the Dock to \(other.name)", moved) && passed
            }
        }
        passed = report("Return Dock to \(home.name)", await mover.moveDock(to: home, in: layout)) && passed
        return passed
    }

    @discardableResult
    private static func report(_ step: String, _ ok: Bool) -> Bool {
        print("\(ok ? "PASS" : "FAIL")  \(step)")
        return ok
    }
}
