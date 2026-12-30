import SwiftUI

/// Where each region stands in the editor, as the core stands them in a window
/// of `size`.
struct BrowserLayoutEditorFrame {
    // MARK: - Variables

    let size: CGSize
    /// The room the regions leave the page.
    let page: CGRect
    /// What holds each corner where its side and its bar are both open.
    let owners: [LayoutCorner: LayoutCornerOwner]
    /// The editor's controls, standing straight on the page's place. A piece
    /// dropped here leaves the layout.
    let tray: CGRect
    /// Every region on show. While one's handle is dragged, it reaches as far
    /// as its edge has come.
    private let edges: [LayoutEdgePlacement]
    private let corners: [LayoutCornerPlacement]
    /// Where each edge has its grip while it is closed.
    private let openings: [StandingOpening]

    // MARK: - Initializers

    /// The regions of a window `size` large as `standing` has them, or none
    /// of them before the core stands it.
    init(standing: StandingLayout?, size: CGSize) {
        let window = standing?.window
        self.size = size
        page = window?.stage.page.rect ?? CGRect(origin: .zero, size: size)
        edges = window?.edges ?? []
        corners = window?.corners ?? []
        tray = standing?.tray.rect ?? page
        openings = standing?.openings ?? []
        owners = Dictionary(corners.map { ($0.corner, $0.owner) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Actions - Reading

    /// The rect of the region along `edge`: for one that is closed, all of
    /// the window's edge a side runs along or the page's a bar does, with no
    /// depth.
    func rect(of edge: LayoutEdge) -> CGRect {
        if let edge = edges.first(where: { $0.edge == edge }) { return edge.frame.rect }
        if edge.isSide { return CGRect(x: edge == .leading ? 0 : size.width, y: 0, width: 0, height: size.height) }
        return CGRect(x: page.minX, y: edge == .top ? 0 : size.height, width: page.width, height: 0)
    }

    /// How deep the region along `edge` stands in the window, which a drag of
    /// its edge starts from: a side's own width, not the narrower one a small
    /// window gives it here.
    func depth(of edge: LayoutEdge) -> CGFloat {
        CGFloat(edges.first { $0.edge == edge }?.depth ?? 0)
    }

    /// The columns the pieces along `edge` stand on: while a side's edge is
    /// dragged, those of the width it lays them out at.
    func columns(along edge: LayoutEdge) -> LayoutGridFacts? {
        edges.first { $0.edge == edge }?.grid
    }

    /// The square where `corner`'s side and bar meet, as wide as the side
    /// and as tall as the bar.
    func rect(of corner: LayoutCorner) -> CGRect {
        corners.first { $0.corner == corner }?.frame.rect ?? .zero
    }

    /// Where the handle of the region along `edge` stands: in the middle of the
    /// region's inner edge.
    func handle(along edge: LayoutEdge) -> CGPoint {
        let rect = rect(of: edge)
        return edge.isSide
            ? CGPoint(x: edge == .leading ? rect.maxX : rect.minX, y: rect.midY)
            : CGPoint(x: rect.midX, y: edge == .top ? rect.maxY : rect.minY)
    }

    /// Where `corner`'s handle stands: the inner tip of the corner, where
    /// the side's inner edge meets the bar's.
    func handle(of corner: LayoutCorner) -> CGPoint {
        let rect = rect(of: corner)
        return CGPoint(
            x: corner.side == .leading ? rect.maxX : rect.minX, y: corner.bar == .top ? rect.maxY : rect.minY)
    }

    /// The corners where a side and a bar are both open, which their
    /// handles give to one or the other, or to the corner itself.
    var handledCorners: [LayoutCorner] {
        LayoutCorner.all.filter { owners[$0] != nil }
    }

    /// Where the grip of each edge that `layout` keeps closed stands, which a
    /// piece dropped on opens. A bar that is open holds a row.
    @MainActor
    func closedEdges(of layout: DeviceLayout) -> [StandingOpening] {
        let open = Set(layout.regions.filter { $0.extent > 0 && ($0.edge.isSide || !$0.items.isEmpty) }.map(\.edge))
        return openings.filter { !open.contains($0.edge) }
    }
}
