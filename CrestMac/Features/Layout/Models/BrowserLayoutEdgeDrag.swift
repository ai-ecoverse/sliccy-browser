import SwiftUI

/// One of the window's edges as the layout editor drags it: an open side's or
/// bar's by its grabber, or a closed one's by its grip.
///
/// The edge follows the pointer between the least and the most depth the core
/// gives it, or as far as it stood where that is past them, and what stands
/// along it lays out at the last stop the edge has room for, so each column or
/// row comes in as the edge reaches it. Let go, it settles at the nearest
/// stop. What the drag goes past either end is set aside, so turning back
/// moves the edge at once.
///
/// Where the edge stands is stored before it is announced, so an edge at rest
/// under the pointer never draws where it stood a moment before; see
/// `BrowserStoreFirstObservable`.
@MainActor
@Observable
final class BrowserLayoutEdgeDrag {
    // MARK: - Variables

    let edge: LayoutEdge
    /// Whether the drag pulls a closed edge open by its grip, rather than an
    /// open one by its grabber.
    let opens: Bool
    /// The layout revision the drag began over, which it ends with.
    let revision: Int64
    /// The pieces that keep the edge from going further back than its least.
    let keepers: [UUID]
    /// How deep the edge draws: as far as the pointer reaches.
    private(set) var reach: CGFloat {
        get { observed(\.reachStorage, as: \.reach) }
        set { publish(newValue, into: \.reachStorage, as: \.reach) }
    }
    @ObservationIgnored private var reachStorage: CGFloat
    /// The stop what stands along the edge lays out at.
    private(set) var stop: LayoutEdgeStop {
        get { observed(\.stopStorage, as: \.stop) }
        set { publish(newValue, into: \.stopStorage, as: \.stop) }
    }
    @ObservationIgnored private var stopStorage: LayoutEdgeStop
    /// Whether the drag has gone past half way to a depth the edge's pieces
    /// keep it from.
    private(set) var isAtFloor: Bool {
        get { observed(\.isAtFloorStorage, as: \.isAtFloor) }
        set { publish(newValue, into: \.isAtFloorStorage, as: \.isAtFloor) }
    }
    @ObservationIgnored private var isAtFloorStorage = false
    @ObservationIgnored private let start: CGFloat
    @ObservationIgnored private let stops: [LayoutEdgeStop]
    /// The depth the edge would settle at next if its pieces let it.
    @ObservationIgnored private let refused: CGFloat?
    /// How far the drag has gone past either end.
    @ObservationIgnored private var slack: CGFloat = 0

    /// The stop nearest where the pointer left the edge.
    var nearest: LayoutEdgeStop {
        stops.min { abs($0.depth - Double(reach)) < abs($1.depth - Double(reach)) } ?? stop
    }

    // MARK: - Initializers

    /// A drag of `edge`, standing `depth` deep, through `stops`; nil where
    /// it has none.
    init?(edge: LayoutEdge, from depth: CGFloat, opens: Bool, stops: LayoutEdgeStops, revision: Int64) {
        guard let first = stops.stops.first else { return nil }
        self.edge = edge
        self.opens = opens
        self.revision = revision
        self.stops = stops.stops
        refused = stops.refused.map { CGFloat($0) }
        keepers = stops.keepers
        start = depth
        reachStorage = depth
        stopStorage = stops.stops.last { $0.from <= Double(depth) + 0.5 } ?? first
    }

    // MARK: - Mutators

    /// Moves the edge `growth` toward the page from where it stood, or back.
    /// Answers whether it came to another stop, and whether it just met its
    /// floor.
    func move(by growth: CGFloat) -> (stop: LayoutEdgeStop?, meetsFloor: Bool) {
        let least = min(start, CGFloat(stops.first?.depth ?? 0))
        let most = max(start, CGFloat(stops.last?.depth ?? 0))
        let wanted = start + growth - slack
        reach = min(most, max(least, wanted))
        slack += wanted - reach
        let fits = stops.last { $0.from <= Double(reach) + 0.5 } ?? stops.first
        let wasAtFloor = isAtFloor
        isAtFloor = refused.map { reach <= least + 0.5 && -slack > (least - $0) / 2 } ?? false
        return (fits == stop ? nil : fits, isAtFloor && !wasAtFloor)
    }

    /// Lays what stands along the edge out at `stop`.
    func settle(at stop: LayoutEdgeStop) {
        self.stop = stop
    }
}

extension BrowserLayoutEdgeDrag: BrowserStoreFirstObservable {}
