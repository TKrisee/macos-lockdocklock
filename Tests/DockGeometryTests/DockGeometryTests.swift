import CoreGraphics
import Testing
@testable import DockGeometry

private func display(_ id: UInt32, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Display {
    Display(id: id, uuid: "uuid-\(id)", name: "Display \(id)", bounds: CGRect(x: x, y: y, width: w, height: h))
}

/// A laptop with an external display to its left, bottoms aligned.
private let laptop = display(1, 0, 0, 1512, 982)
private let external = display(4, -1920, -98, 1920, 1080)

@Suite struct SideBySide {
    let layout = DisplayLayout(displays: [laptop, external], edge: .bottom)

    @Test func blocksBottomEdgeOfOtherDisplayOnly() {
        let barrier = EdgeBarrier(layout: layout, target: laptop)
        #expect(barrier.correction(for: CGPoint(x: -900, y: 981.99)) == CGPoint(x: -900, y: 980))
        #expect(barrier.correction(for: CGPoint(x: 700, y: 981.99)) == nil)
        #expect(barrier.correction(for: CGPoint(x: -900, y: 500)) == nil)
    }

    @Test func correctedPointIsStable() throws {
        let barrier = EdgeBarrier(layout: layout, target: laptop)
        let corrected = try #require(barrier.correction(for: CGPoint(x: -900, y: 981.99)))
        #expect(barrier.correction(for: corrected) == nil)
    }

    @Test func targetCanBeTheExternalDisplay() {
        let barrier = EdgeBarrier(layout: layout, target: external)
        #expect(barrier.correction(for: CGPoint(x: 700, y: 981.99)) == CGPoint(x: 700, y: 980))
        #expect(barrier.correction(for: CGPoint(x: -900, y: 981.99)) == nil)
    }

    @Test func hotCornersStayReachable() {
        let barrier = EdgeBarrier(layout: layout, target: external, hotCorners: HotCorners(atEnd: true))
        #expect(barrier.correction(for: CGPoint(x: 1511.99, y: 981.99)) == nil)
        #expect(barrier.correction(for: CGPoint(x: 1500, y: 981.99)) == CGPoint(x: 1500, y: 980))
        #expect(barrier.correction(for: CGPoint(x: 0, y: 981.99)) == CGPoint(x: 0, y: 980))
    }

    @Test func pushPointIsBottomCenter() {
        #expect(layout.pushPoint(for: external) == CGPoint(x: -960, y: 981.99))
    }

    @Test func locatesVisibleAndAutoHiddenDock() {
        #expect(layout.display(hostingDockFrame: CGRect(x: 300, y: 917, width: 900, height: 60)) == laptop)
        #expect(layout.display(hostingDockFrame: CGRect(x: 300, y: 984, width: 900, height: 60)) == laptop)
        #expect(layout.display(hostingDockFrame: CGRect(x: -1400, y: 917, width: 900, height: 60)) == external)
    }
}

@Suite struct Stacked {
    let upper = display(2, -200, -1080, 1920, 1080)
    let layoutDisplays = [laptop, display(2, -200, -1080, 1920, 1080)]

    @Test func pointerCanStillCrossBetweenDisplays() {
        let layout = DisplayLayout(displays: layoutDisplays, edge: .bottom)
        let barrier = EdgeBarrier(layout: layout, target: laptop)
        // Directly above the laptop: this is the way down, never block it.
        #expect(barrier.correction(for: CGPoint(x: 700, y: -0.01)) == nil)
        // The overhanging corners are dead ends and can attract the Dock.
        #expect(barrier.correction(for: CGPoint(x: -100, y: -0.01)) == CGPoint(x: -100, y: -2))
        #expect(barrier.correction(for: CGPoint(x: 1600, y: -0.01)) == CGPoint(x: 1600, y: -2))
    }

    @Test func freeSegmentsAreTheOverhangs() {
        let layout = DisplayLayout(displays: layoutDisplays, edge: .bottom)
        #expect(layout.freeSegments(of: upper) == [-200...0, 1512...1720])
        #expect(layout.pushPoint(for: upper) == CGPoint(x: 1616, y: -0.01))
    }

    @Test func fullyCoveredDisplayCannotHostDock() {
        let covered = display(3, 0, -900, 1512, 900)
        let layout = DisplayLayout(displays: [laptop, covered], edge: .bottom)
        #expect(!layout.canHostDock(covered))
        #expect(layout.canHostDock(laptop))
    }

    @Test func autoHiddenDockOfUpperDisplayIsNotAttributedToLower() {
        let layout = DisplayLayout(displays: layoutDisplays, edge: .bottom)
        #expect(layout.display(hostingDockFrame: CGRect(x: 300, y: 2, width: 900, height: 60)) == upper)
    }
}

@Suite struct SideDock {
    @Test func leftDockOnlyBlocksOuterEdge() {
        let layout = DisplayLayout(displays: [laptop, external], edge: .left)
        // The laptop's left edge borders the external display except below/above it.
        #expect(!layout.canHostDock(laptop))
        let barrier = EdgeBarrier(layout: layout, target: laptop)
        #expect(barrier.correction(for: CGPoint(x: -1920, y: 300)) == CGPoint(x: -1918, y: 300))
        #expect(EdgeBarrier(layout: layout, target: external).correction(for: CGPoint(x: 0, y: 300)) == nil)
    }

    @Test func rightDock() {
        let layout = DisplayLayout(displays: [laptop, external], edge: .right)
        let barrier = EdgeBarrier(layout: layout, target: external)
        #expect(barrier.correction(for: CGPoint(x: 1511.99, y: 300)) == CGPoint(x: 1510, y: 300))
        #expect(layout.pushPoint(for: laptop) == CGPoint(x: 1511.99, y: 491))
    }
}
