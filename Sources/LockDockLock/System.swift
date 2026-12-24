import AppKit
import DockGeometry
import os

let log = Logger(subsystem: "dev.lockdocklock.LockDockLock", category: "app")

/// Reads display and Dock state from the system.
@MainActor
enum System {
    static func currentLayout() -> DisplayLayout {
        let displays = NSScreen.screens.compactMap { screen -> Display? in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let id = screen.deviceDescription[key] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
            else { return nil }
            return Display(
                id: id,
                uuid: CFUUIDCreateString(nil, uuid) as String,
                name: screen.localizedName,
                bounds: CGDisplayBounds(id)
            )
        }
        return DisplayLayout(displays: displays, edge: dockEdge)
    }

    private static var dockEdge: DockEdge {
        let value = CFPreferencesCopyAppValue("orientation" as CFString, "com.apple.dock" as CFString)
        return (value as? String).flatMap(DockEdge.init) ?? .bottom
    }

    /// Hot corners set in System Settings, at the ends of the given edge.
    static func hotCorners(on edge: DockEdge) -> HotCorners {
        func isSet(_ corner: String) -> Bool {
            let value = CFPreferencesCopyAppValue("wvous-\(corner)-corner" as CFString, "com.apple.dock" as CFString)
            // 0 and 1 both mean that the corner does nothing.
            return (value as? Int ?? 0) > 1
        }
        return switch edge {
        case .bottom: HotCorners(atStart: isSet("bl"), atEnd: isSet("br"))
        case .left: HotCorners(atStart: isSet("tl"), atEnd: isSet("bl"))
        case .right: HotCorners(atStart: isSet("tr"), atEnd: isSet("br"))
        }
    }

    static func refreshDockPreferences() {
        CFPreferencesAppSynchronize("com.apple.dock" as CFString)
    }

    // MARK: Accessibility

    static var hasAccessibilityPermission: Bool { AXIsProcessTrusted() }

    static func requestAccessibilityPermission() {
        // Literal value of kAXTrustedCheckOptionPrompt, which Swift 6 rejects
        // because it is imported as a mutable global.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// The Dock's frame in global coordinates. Needs Accessibility permission.
    static func dockFrame() -> CGRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.5)
        let children = attribute(kAXChildrenAttribute, of: app) as? [AXUIElement] ?? []
        guard let list = children.first(where: { attribute(kAXRoleAttribute, of: $0) as? String == kAXListRole }),
              let positionValue = attribute(kAXPositionAttribute, of: list),
              let sizeValue = attribute(kAXSizeAttribute, of: list),
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &frame.origin),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &frame.size)
        else { return nil }
        return frame
    }

    static func displayHostingDock(in layout: DisplayLayout) -> Display? {
        dockFrame().flatMap(layout.display(hostingDockFrame:))
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    // MARK: User activity

    /// Whether moving the pointer on the user's behalf would get in their way
    /// (or be pointless because nobody is at the screen).
    static var isBadTimeToMovePointer: Bool {
        if NSEvent.pressedMouseButtons != 0 { return true }
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { return true }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if session?["CGSSessionScreenIsLocked"] as? Bool == true { return true }
        if session?[kCGSessionOnConsoleKey as String] as? Bool == false { return true }
        return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved) < 0.4
    }
}
