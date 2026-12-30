import SwiftUI

/// What sizes one edge of the window being arranged: a grip on the edge of an
/// open side or bar, or the button that opens a closed one. A finger drags it,
/// and a tap takes the next size.
struct MobileLayoutEdgeGrip: View {
    // MARK: - Types

    /// A finger on the grip, how far the edge reached as it began, and what
    /// it asks for by now.
    private struct Hold {
        let start: CGPoint
        let extent: CGFloat
        var edit: LayoutEdit?
    }

    // MARK: - Static Variables

    private static let pill = CGSize(width: 5, height: 52)
    private static let reach: CGFloat = 140
    private static let pillOpacity = 0.5
    private static let labelFill = 0.1
    private static let labelHeight: CGFloat = 24
    /// How far a bar's grip goes inward to open a row, and outward to close
    /// one.
    private static let opensRow: CGFloat = 26
    private static let closesRow: CGFloat = -20
    /// How much VoiceOver widens a side at a time.
    private static let step: CGFloat = 20

    // MARK: - Variables

    let edge: LayoutEdge
    let ground: MobileLayoutGround
    let session: MobileLayoutEditorSession
    /// The window's own width for its sidebar.
    @Binding var sidebarWidth: CGFloat

    @State private var hold: Hold?

    private var isOpen: Bool { ground.isOpen(edge) }
    private var isWide: Bool { extent > CGFloat(LayoutEdge.railMaximumWidth) }
    private var isSidebar: Bool { ground.placement.sidebar?.edge == edge }
    /// How far the edge reaches: a side's width as the window draws it, or a
    /// bar's rows.
    private var extent: CGFloat {
        edge.isSide ? ground.width(of: edge) : CGFloat(session.map?.lines(along: edge).count ?? 0)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        let name = String(localized: edge.seenTitle)
        Group {
            if isOpen {
                Capsule()
                    .fill(.primary.opacity(Self.pillOpacity))
                    .frame(
                        width: edge.isSide ? Self.pill.width : Self.pill.height,
                        height: edge.isSide ? Self.pill.height : Self.pill.width)
            } else {
                opener(name)
            }
        }
        .frame(
            width: edge.isSide ? CrestLayout.touchHitTarget : Self.reach,
            height: edge.isSide ? Self.reach : CrestLayout.touchHitTarget
        )
        .contentShape(.rect)
        .onTapGesture(perform: takeNextSize)
        .gesture(
            MobileLayoutCarry(
                lift: { _ in hold = nil }, move: pull, drop: { settle(hold?.edit) }, cancel: { settle(nil) })
        )
        .accessibilityElement()
        .accessibilityLabel(isOpen ? Text(verbatim: name) : Text("Add \(name)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, takeNextSize)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: grow(by: 1)
            case .decrement: grow(by: -1)
            @unknown default: break
            }
        }
        .position(center)
    }

    private func opener(_ name: String) -> some View {
        Label {
            Text(name)
        } icon: {
            Image(systemName: "plus")
        }
        .labelIconToTitleSpacing(CrestSpacing.extraSmall)
        .font(CrestTypography.compactControlGlyph)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, CrestSpacing.medium)
        .frame(height: Self.labelHeight)
        .background(.primary.opacity(Self.labelFill), in: .capsule)
        .rotationEffect(.degrees(edge.isSide ? -90 : 0))
    }

    /// The middle of the tray's edge, or of the room outside it while the
    /// window's own is closed.
    private var center: CGPoint {
        let tray = ground.tray
        let (inward, out) = (ground.inward(from: edge), isOpen ? 0 : MobileLayoutGround.closedEdge / 2)
        guard edge.isSide else {
            return CGPoint(x: tray.midX, y: inward.dy > 0 ? tray.minY - out : tray.maxY + out)
        }
        return CGPoint(x: inward.dx > 0 ? tray.minX - out : tray.maxX + out, y: tray.midY)
    }

    // MARK: - Actions - Sizing

    /// Has the edge follow the finger from where it began to move, so the edge
    /// never jumps to it.
    private func pull(to point: CGPoint) {
        let point = ground.reading(point)
        guard let hold else {
            hold = Hold(start: point, extent: extent)
            return
        }
        let way = ground.inward(from: edge)
        let pulled = (point.x - hold.start.x) * way.dx + (point.y - hold.start.y) * way.dy
        let edit = edge.isSide ? width(hold.extent + pulled) : rows(hold.extent + rowsPulled(by: pulled))
        self.hold?.edit = edit
        guard let reached = session.size(edge, by: edit), isSidebar, reached > CGFloat(LayoutEdge.railMaximumWidth)
        else { return }
        sidebarWidth = reached
    }

    /// Leaves the edge as `edit` has it, or without one as it was before a
    /// finger took it. The window goes back to the width it had for a sidebar
    /// that ends as anything but a wide one, so opening it again finds it.
    private func settle(_ edit: LayoutEdit?) {
        let held = hold
        hold = nil
        let isMade = session.settle(by: edit)
        guard isSidebar else { return }
        let rail = CGFloat(LayoutEdge.railMaximumWidth)
        if isMade, let reached = session.map?.extent(of: edge), reached > rail {
            sidebarWidth = reached
            session.keep(sidebarWidth: reached)
        } else if let held, held.extent > rail {
            sidebarWidth = held.extent
        }
    }

    /// The next size: for a side a rail, then as wide as the window gives it;
    /// for a bar one row fewer where one stands empty, or else one more.
    private func takeNextSize() {
        guard edge.isSide else {
            let next = [rows(extent - 1), rows(extent + 1)].first(where: session.changes)
            return next.map(settle) ?? session.refuse()
        }
        let isRail = isOpen && !isWide
        let wide = isSidebar ? sidebarWidth : CGFloat(LayoutEdge.standardSideWidth)
        settle(width(isRail ? wide : CGFloat(LayoutEdge.railMaximumWidth)))
    }

    private func grow(by steps: CGFloat) {
        guard edge.isSide else { return settle(rows(extent + steps)) }
        guard isWide || steps < 0 else { return takeNextSize() }
        settle(width(isWide ? extent + steps * Self.step : 0))
    }

    /// The side `extent` wide. The sidebar stops at the widest its own edge can
    /// be dragged to, since the window keeps the width.
    private func width(_ extent: CGFloat) -> LayoutEdit {
        let widest = isSidebar ? BrowserChromeLayout.sidebarMaximumWidth : .infinity
        return .setTouchSideWidth(SetTouchSideWidth(edge: edge, extent: Double(min(max(0, extent), widest))))
    }

    private func rows(_ count: CGFloat) -> LayoutEdit {
        .setLayoutBarRows(SetLayoutBarRows(edge: edge, rows: Int(max(0, count))))
    }

    private func rowsPulled(by inward: CGFloat) -> CGFloat {
        inward > Self.opensRow ? 1 : inward < Self.closesRow ? -1 : 0
    }
}
