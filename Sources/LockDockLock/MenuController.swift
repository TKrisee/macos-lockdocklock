import AppKit
import DockGeometry
import ServiceManagement

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private let keeper: DockKeeper
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    init(keeper: DockKeeper) {
        self.keeper = keeper
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        keeper.onStatusChange = { [weak self] in self?.updateIcon() }
        updateIcon()
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "LockDockLock")
        if case .locked = keeper.status {
            button.appearsDisabled = false
        } else {
            button.appearsDisabled = true
        }
        button.toolTip = statusText
    }

    private var statusText: String {
        switch keeper.status {
        case .off: "Off: the Dock can move freely"
        case .needsPermission: "Needs Accessibility permission"
        case .singleDisplay: "Only one display connected"
        case .targetMissing(let name): "\(name) is not connected"
        case .targetCovered(let name): "\(name) has no free edge for the Dock"
        case .moving(let name): "Moving the Dock to \(name)…"
        case .couldNotMove(let name): "Couldn't move the Dock to \(name)"
        case .locked(let name): "Dock locked to \(name)"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(statusText, to: menu, action: nil)
        if keeper.status == .needsPermission {
            add("Grant Accessibility Permission…", to: menu, action: #selector(grantPermission))
        }
        menu.addItem(.separator())

        menu.addItem(.sectionHeader(title: "Keep the Dock on"))
        for display in keeper.layout.displays {
            let hostable = keeper.layout.canHostDock(display)
            let title = hostable ? display.name : "\(display.name) (no free edge)"
            let item = add(title, to: menu, action: hostable ? #selector(chooseDisplay(_:)) : nil)
            item.representedObject = display.uuid
            item.state = display.uuid == keeper.targetUUID ? .on : .off
        }
        if let target = keeper.targetUUID, !keeper.layout.displays.contains(where: { $0.uuid == target }) {
            add("\(keeper.targetName) (not connected)", to: menu, action: nil).state = .on
        }
        menu.addItem(.separator())

        add("Lock the Dock", to: menu, action: #selector(toggleEnabled)).state = keeper.isEnabled ? .on : .off
        add("Launch at Login", to: menu, action: #selector(toggleLaunchAtLogin)).state =
            SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        add("Quit LockDockLock", to: menu, action: #selector(quit), key: "q")
    }

    @discardableResult
    private func add(_ title: String, to menu: NSMenu, action: Selector?, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = action != nil
        menu.addItem(item)
        return item
    }

    @objc private func chooseDisplay(_ sender: NSMenuItem) {
        guard let display = keeper.layout.displays.first(where: { $0.uuid == sender.representedObject as? String })
        else { return }
        keeper.setTarget(display)
    }

    @objc private func toggleEnabled() {
        keeper.isEnabled.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            log.error("Launch at login: \(error.localizedDescription, privacy: .public)")
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    @objc private func grantPermission() {
        System.requestAccessibilityPermission()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
