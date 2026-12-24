import CoreGraphics

// All coordinates are global display coordinates as used by CoreGraphics
// events: the origin is the top-left of the main display and y grows downwards.

/// The screen edge the Dock is attached to (System Settings > Desktop & Dock).
public enum DockEdge: String, Sendable {
    case bottom, left, right
}

public struct Display: Equatable, Sendable {
    public let id: CGDirectDisplayID
    /// Stable across reconnects and reboots, unlike `id`.
    public let uuid: String
    public let name: String
    public let bounds: CGRect

    public init(id: CGDirectDisplayID, uuid: String, name: String, bounds: CGRect) {
        self.id = id
        self.uuid = uuid
        self.name = name
        self.bounds = bounds
    }
}

public struct DisplayLayout: Equatable, Sendable {
    public let displays: [Display]
    public let edge: DockEdge

    /// A free stretch shorter than this is not considered able to host the Dock.
    static let minimumFreeLength: CGFloat = 8

    public init(displays: [Display], edge: DockEdge) {
        self.displays = displays
        self.edge = edge
    }

    /// The parts of the display's Dock edge that don't border another display.
    /// The pointer only stops on these parts, so only they can attract the Dock.
    public func freeSegments(of display: Display) -> [ClosedRange<CGFloat>] {
        let own = span(of: display.bounds)
        var free = [own]
        for other in displays where other.id != display.id && touchesDockEdge(of: display.bounds, other.bounds) {
            let taken = span(of: other.bounds)
            free = free.flatMap { segment -> [ClosedRange<CGFloat>] in
                guard taken.lowerBound < segment.upperBound, taken.upperBound > segment.lowerBound else {
                    return [segment]
                }
                var rest: [ClosedRange<CGFloat>] = []
                if taken.lowerBound > segment.lowerBound { rest.append(segment.lowerBound...taken.lowerBound) }
                if taken.upperBound < segment.upperBound { rest.append(taken.upperBound...segment.upperBound) }
                return rest
            }
        }
        return free
    }

    public func canHostDock(_ display: Display) -> Bool {
        pushPoint(for: display) != nil
    }

    /// Where to push the pointer to call the Dock to `display`, or nil if its
    /// whole Dock edge borders other displays.
    public func pushPoint(for display: Display) -> CGPoint? {
        let longest = freeSegments(of: display).max { $0.length < $1.length }
        guard let segment = longest, segment.length >= Self.minimumFreeLength else { return nil }
        let along = (segment.lowerBound + segment.upperBound) / 2
        // Real pointer events stop a fraction of a point short of the far edges.
        switch edge {
        case .bottom: return CGPoint(x: along, y: display.bounds.maxY - 0.01)
        case .left: return CGPoint(x: display.bounds.minX, y: along)
        case .right: return CGPoint(x: display.bounds.maxX - 0.01, y: along)
        }
    }

    /// Which display a Dock with this frame belongs to. Also works for an
    /// auto-hidden Dock, whose frame lies just outside its display.
    public func display(hostingDockFrame frame: CGRect) -> Display? {
        let along = edge == .bottom ? frame.midX : frame.midY
        let aligned = displays.filter { span(of: $0.bounds).contains(along) }
        return (aligned.isEmpty ? displays : aligned).min {
            edgeDistance($0.bounds, frame) < edgeDistance($1.bounds, frame)
        }
    }

    private func edgeDistance(_ bounds: CGRect, _ frame: CGRect) -> CGFloat {
        switch edge {
        case .bottom: return abs(bounds.maxY - frame.midY)
        case .left: return abs(bounds.minX - frame.midX)
        case .right: return abs(bounds.maxX - frame.midX)
        }
    }

    func span(of rect: CGRect) -> ClosedRange<CGFloat> {
        edge == .bottom ? rect.minX...rect.maxX : rect.minY...rect.maxY
    }

    private func touchesDockEdge(of rect: CGRect, _ other: CGRect) -> Bool {
        switch edge {
        case .bottom: return abs(other.minY - rect.maxY) < 1
        case .left: return abs(other.maxX - rect.minX) < 1
        case .right: return abs(other.minX - rect.maxX) < 1
        }
    }
}

/// Which ends of the Dock edge have a hot corner that must stay reachable.
/// The start is the left end of a bottom edge, or the top end of a side edge.
public struct HotCorners: Equatable, Sendable {
    public let atStart: Bool
    public let atEnd: Bool

    public init(atStart: Bool = false, atEnd: Bool = false) {
        self.atStart = atStart
        self.atEnd = atEnd
    }
}

/// Keeps the pointer a couple of points away from the Dock edge of every
/// display except the target, so macOS never sees the push that moves the Dock.
public struct EdgeBarrier: Equatable, Sendable {
    static let hotCornerSize: CGFloat = 4

    private struct Wall: Equatable, Sendable {
        let bounds: CGRect
        let segments: [ClosedRange<CGFloat>]
    }

    private let walls: [Wall]
    private let edge: DockEdge
    private let inset: CGFloat

    public init(layout: DisplayLayout, target: Display, hotCorners: HotCorners = HotCorners(), inset: CGFloat = 2) {
        self.edge = layout.edge
        self.inset = inset
        self.walls = layout.displays
            .filter { $0.id != target.id }
            .map { display in
                let full = layout.span(of: display.bounds)
                let start = full.lowerBound + (hotCorners.atStart ? Self.hotCornerSize : 0)
                let end = full.upperBound - (hotCorners.atEnd ? Self.hotCornerSize : 0)
                let segments = layout.freeSegments(of: display)
                    .filter { $0.upperBound > start && $0.lowerBound < end }
                    .map { max($0.lowerBound, start)...min($0.upperBound, end) }
                return Wall(bounds: display.bounds, segments: segments)
            }
            .filter { !$0.segments.isEmpty }
    }

    /// The nearest allowed position, or nil if `point` is fine as it is.
    public func correction(for point: CGPoint) -> CGPoint? {
        for wall in walls where wall.bounds.contains(point) {
            let along = edge == .bottom ? point.x : point.y
            guard wall.segments.contains(where: { $0.contains(along) }) else { return nil }
            switch edge {
            case .bottom:
                let limit = wall.bounds.maxY - inset
                return point.y > limit ? CGPoint(x: point.x, y: limit) : nil
            case .left:
                let limit = wall.bounds.minX + inset
                return point.x < limit ? CGPoint(x: limit, y: point.y) : nil
            case .right:
                let limit = wall.bounds.maxX - inset
                return point.x > limit ? CGPoint(x: limit, y: point.y) : nil
            }
        }
        return nil
    }
}

private extension ClosedRange where Bound == CGFloat {
    var length: CGFloat { upperBound - lowerBound }
}
