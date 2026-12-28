import SwiftUI

/// The wide window as its editor sees it: where the sides, the bars, the
/// system's column and the page between them stand. Everything here is counted
/// from the window's leading top corner, while the system reports frames and
/// touches from its left one, so `reading` turns those round once. The layout's
/// own sides are the window's left and right whichever way it reads, so its
/// leading one is the leading edge only where the window reads from the left.
@MainActor
struct MobileLayoutGround: @MainActor Equatable {
    // MARK: - Static Variables

    /// The room the tray leaves at a closed edge, for the button that opens
    /// it.
    static let closedEdge: CGFloat = 32
    /// The room between the tray and a bar.
    private static let barGap: CGFloat = 6
    /// How far visionOS's toolbar reaches up over the window it hangs under,
    /// which the button of a closed bottom edge stays clear of.
    private static let ornamentReach: CGFloat = {
        #if os(visionOS)
            20
        #else
            0
        #endif
    }()
    /// The narrowest the system's column stands beside the window.
    private static let leastColumn: CGFloat = 40

    // MARK: - Variables

    let placement: TouchWindowPlacement
    /// Whether the sidebar is out of sight, so the bars and the page have its
    /// room.
    let hidesSidebar: Bool
    /// The whole window, as the system reports it.
    private let window: CGRect
    private let safeArea: EdgeInsets
    private let direction: LayoutDirection

    var size: CGSize { window.size }

    /// The room between the sides and the bars, which is the page's.
    var page: CGRect {
        let (leading, trailing) = (width(of: side(at: .leading)), width(of: side(at: .trailing)))
        let top = depth(of: placement.top, off: topBarClearsCorners ? MobileLayoutBar.cornerTopInset : 0)
        // A bar under the page stands off the window's own edge, and takes the
        // room the system keeps free there into its own.
        let bottom =
            placement.bottom == nil ? safeArea.bottom : depth(of: placement.bottom, off: MobileLayoutBar.bottomInset)
        return CGRect(
            x: safeArea.leading + leading, y: safeArea.top + top,
            width: max(0, size.width - safeArea.leading - safeArea.trailing - leading - trailing),
            height: max(0, size.height - safeArea.top - top - bottom))
    }

    /// The page's room with what the window's own edges add to it, all of
    /// which the page may show in.
    var cover: CGRect {
        let page = page
        let top = isOpen(.top) ? page.minY : 0
        let bottom = isOpen(.bottom) ? page.maxY : size.height
        return CGRect(x: page.minX, y: top, width: page.width, height: bottom - top)
    }

    /// Where the tray stands: against the open sides, and clear of the closed
    /// edges.
    var tray: CGRect {
        let page = page
        let leading = isOpen(side(at: .leading)) ? 0 : Self.closedEdge
        let trailing = isOpen(side(at: .trailing)) ? 0 : Self.closedEdge
        let top = isOpen(.top) ? Self.barGap : Self.closedEdge
        let bottom = isOpen(.bottom) ? Self.barGap : Self.closedEdge + Self.ornamentReach
        return CGRect(
            x: page.minX + leading, y: page.minY + top, width: max(0, page.width - leading - trailing),
            height: max(0, page.height - top - bottom))
    }

    /// The edges a person sizes: all but the one the system draws, and the
    /// sidebar's while it is hidden.
    var sizableEdges: [LayoutEdge] {
        LayoutEdge.all.filter { $0 != placement.column?.edge && !(hidesSidebar && $0 == placement.sidebar?.edge) }
    }

    /// Where the system draws its column, or nil where it draws none.
    var systemColumn: CGRect? { placement.column == nil ? nil : column }

    var readsRightToLeft: Bool { direction == .rightToLeft }

    /// Whether the system's column runs across the window's top, as it does
    /// while the window stands upright.
    var columnRunsAcross: Bool { column.width > column.height }

    /// Whether the page's room starts in the display's own round corners,
    /// beside the system's column, where a top bar stands lower.
    private var startsInCorners: Bool {
        placement.column != nil && !columnRunsAcross && width(of: side(at: .leading)) == 0
    }

    /// Whether a top bar stands lower for round corners: the display's, or a
    /// visionOS window's own.
    private var topBarClearsCorners: Bool {
        #if os(visionOS)
            true
        #else
            startsInCorners
        #endif
    }

    /// Where the system draws its column: beside the window's room, on the side
    /// the device has it whichever edge the layout counts it to, or over that
    /// room where nothing stands beside it.
    private var column: CGRect {
        guard placement.column != nil else { return .zero }
        let isLeading = safeArea.leading > safeArea.trailing
        let beside = max(safeArea.leading, safeArea.trailing)
        guard beside >= Self.leastColumn else {
            return CGRect(x: 0, y: 0, width: size.width, height: safeArea.top)
        }
        return CGRect(x: isLeading ? 0 : size.width - beside, y: 0, width: beside, height: size.height)
    }

    // MARK: - Initializers

    /// The window `proxy` measures the room of, within its safe area.
    init(_ proxy: GeometryProxy, placement: TouchWindowPlacement, hidesSidebar: Bool, direction: LayoutDirection) {
        self.placement = placement
        self.hidesSidebar = hidesSidebar
        self.direction = direction
        safeArea = proxy.safeAreaInsets
        let room = proxy.frame(in: .global)
        let left = direction == .leftToRight ? safeArea.leading : safeArea.trailing
        window = CGRect(
            x: room.minX - left, y: room.minY - safeArea.top,
            width: room.width + safeArea.leading + safeArea.trailing,
            height: room.height + safeArea.top + safeArea.bottom)
    }

    // MARK: - Actions - Reading

    /// `point`, as the system reported it, counted as this window reads.
    func reading(_ point: CGPoint) -> CGPoint {
        let x = point.x - window.minX
        return CGPoint(x: direction == .leftToRight ? x : size.width - x, y: point.y - window.minY)
    }

    func reading(_ frame: CGRect) -> CGRect {
        let x = direction == .leftToRight ? frame.minX - window.minX : window.maxX - frame.maxX
        return CGRect(x: x, y: frame.minY - window.minY, width: frame.width, height: frame.height)
    }

    /// Where `point` lies on the whole window, for what grows from there. The
    /// system counts it from the left whichever way the window reads.
    func anchor(at point: CGPoint) -> UnitPoint {
        let x = point.x / max(size.width, 1)
        return UnitPoint(x: direction == .leftToRight ? x : 1 - x, y: point.y / max(size.height, 1))
    }

    // MARK: - Actions - Measuring

    func isOpen(_ edge: LayoutEdge) -> Bool {
        edge == placement.column?.edge || side(along: edge) != nil || bar(along: edge) != nil
    }

    /// The way from `edge` to the middle of the window, as the window reads.
    func inward(from edge: LayoutEdge) -> CGVector {
        let inward = edge.inward
        return CGVector(dx: direction == .leftToRight ? inward.x : -inward.x, dy: inward.y)
    }

    /// How wide the side along `edge` stands, or nothing while it is closed.
    func width(of edge: LayoutEdge) -> CGFloat {
        CGFloat(side(along: edge)?.width ?? 0)
    }

    /// The room `edge` has, out to the window's own.
    func room(of edge: LayoutEdge) -> CGRect {
        guard edge != placement.column?.edge else { return column }
        let page = page
        let inward = inward(from: edge)
        guard edge.isSide else {
            let y = inward.dy > 0 ? 0 : page.maxY
            return CGRect(
                x: page.minX, y: y, width: page.width, height: inward.dy > 0 ? page.minY : size.height - page.maxY)
        }
        let x = inward.dx > 0 ? 0 : page.maxX
        return CGRect(x: x, y: 0, width: inward.dx > 0 ? page.minX : size.width - page.maxX, height: size.height)
    }

    /// The side of the layout that stands at `edge` of the window.
    private func side(at edge: HorizontalEdge) -> LayoutEdge {
        (edge == .leading) == (direction == .leftToRight) ? .leading : .trailing
    }

    private func side(along edge: LayoutEdge) -> TouchSidePlacement? {
        [hidesSidebar ? nil : placement.sidebar, placement.otherSide].compactMap(\.self).first { $0.edge == edge }
    }

    private func bar(along edge: LayoutEdge) -> TouchBarPlacement? {
        [placement.top, placement.bottom].compactMap(\.self).first { $0.edge == edge }
    }

    /// How deep a bar is, with the room it stands `off` the window's edge by.
    private func depth(of bar: TouchBarPlacement?, off inset: CGFloat) -> CGFloat {
        bar.map { CGFloat($0.rows.count) * MobileLayoutBar.rowHeight + inset } ?? 0
    }
}
