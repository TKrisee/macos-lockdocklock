import AppKit

setvbuf(stdout, nil, _IOLBF, 0)

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

if CommandLine.arguments.contains("--self-test") {
    Task { @MainActor in
        exit(await SelfTest.run() ? 0 : 1)
    }
    app.run()
}

// Two instances would fight over the pointer.
let running = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
if running.contains(where: { $0 != .current }) {
    log.notice("Already running")
    exit(0)
}

let keeper = DockKeeper()
let menuController = MenuController(keeper: keeper)
keeper.start()
if !System.hasAccessibilityPermission {
    System.requestAccessibilityPermission()
}
app.run()
