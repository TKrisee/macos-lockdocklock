import AppKit
import DockGeometry

/// Decides where the Dock belongs, keeps the pointer guard in line with that,
/// and brings the Dock back whenever it ends up somewhere else.
@MainActor
final class DockKeeper {
    enum Status: Equatable {
        case off
        case needsPermission
        case singleDisplay
        case targetMissing(String)
        case targetCovered(String)
        case moving(String)
        case couldNotMove(String)
        case locked(String)
    }

    private enum Key {
        static let enabled = "enabled"
        static let targetUUID = "targetDisplayUUID"
        static let targetName = "targetDisplayName"
    }

    private static let maxFailedMoves = 3

    let pointerGuard = PointerGuard()
    private(set) var layout = System.currentLayout()
    private(set) var status = Status.off {
        didSet {
            guard status != oldValue else { return }
            log.notice("Status: \(String(describing: self.status), privacy: .public)")
            onStatusChange?()
        }
    }
    var onStatusChange: (() -> Void)?

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var isMoving = false
    private var failedMoves = 0
    private var layoutChangedAt = Date.distantPast

    var isEnabled: Bool {
        get { defaults.object(forKey: Key.enabled) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: Key.enabled)
            retry()
        }
    }

    var targetUUID: String? { defaults.string(forKey: Key.targetUUID) }
    var targetName: String { defaults.string(forKey: Key.targetName) ?? "The chosen display" }

    func setTarget(_ display: Display) {
        defaults.set(display.uuid, forKey: Key.targetUUID)
        defaults.set(display.name, forKey: Key.targetName)
        log.notice("Target: \(display.name, privacy: .public)")
        retry()
    }

    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.retry() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { self.retry() }
        }
        // Catches what has no notification: permission changes, a restarted
        // Dock, a changed Dock edge, and the user no longer using the mouse.
        let timer = Timer(timeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { self.update() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        update()
    }

    /// Like `update`, but also gives a Dock that refused to move another chance.
    private func retry() {
        failedMoves = 0
        update()
    }

    private func update() {
        guard !isMoving else { return }
        System.refreshDockPreferences()
        let newLayout = System.currentLayout()
        if newLayout != layout {
            layout = newLayout
            layoutChangedAt = .now
            failedMoves = 0
        }

        // A tap that outlives its permission can freeze the pointer.
        guard isEnabled, System.hasAccessibilityPermission, pointerGuard.start() else {
            pointerGuard.stop()
            status = isEnabled ? .needsPermission : .off
            return
        }

        let dockDisplay = System.displayHostingDock(in: layout)
        if targetUUID == nil, let dockDisplay {
            // First run: keep the Dock where it is.
            setTarget(dockDisplay)
            return
        }

        guard let target = layout.displays.first(where: { $0.uuid == targetUUID }) else {
            pointerGuard.setBarrier(nil)
            status = .targetMissing(targetName)
            return
        }
        guard layout.displays.count > 1 else {
            pointerGuard.setBarrier(nil)
            status = .singleDisplay
            return
        }
        guard layout.canHostDock(target) else {
            pointerGuard.setBarrier(nil)
            status = .targetCovered(target.name)
            return
        }

        pointerGuard.setBarrier(EdgeBarrier(
            layout: layout,
            target: target,
            hotCorners: System.hotCorners(on: layout.edge)
        ))
        guard let dockDisplay, dockDisplay != target else {
            // No readable Dock frame means the Dock is restarting; check again later.
            if dockDisplay != nil {
                failedMoves = 0
                status = .locked(target.name)
            }
            return
        }
        guard failedMoves < Self.maxFailedMoves else {
            status = .couldNotMove(target.name)
            return
        }
        status = .moving(target.name)
        // macOS moves the Dock around itself while displays settle.
        guard Date.now.timeIntervalSince(layoutChangedAt) > 2, !System.isBadTimeToMovePointer else { return }
        bringDock(to: target)
    }

    private func bringDock(to target: Display) {
        isMoving = true
        Task {
            let moved = await DockMover(pointerGuard: pointerGuard).moveDock(to: target, in: layout)
            log.notice("Moving Dock to \(target.name, privacy: .public): \(moved ? "done" : "failed", privacy: .public)")
            failedMoves = moved ? 0 : failedMoves + 1
            isMoving = false
            update()
        }
    }
}
