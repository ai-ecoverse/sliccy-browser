import SwiftUI

/// One action in the editor's tray: its icon on a plate as large as the
/// button it makes, and its name under it. Dragged out, it becomes a button
/// where it lands; clicked, it goes where it first fits. One the layout
/// already holds has a check, and a click picks its button. What of it scrolls
/// under its section's title is cut away there and takes no press.
struct BrowserLayoutEditorActionTile: View {
    // MARK: - Static Variables

    /// How large the icon draws.
    private static let symbolSize: CGFloat = 15
    /// How far down the tile its plate reaches. With the plate out of sight,
    /// what is left is no button.
    private static let plateFoot = BrowserLayoutEditorTray.badgeReach + BrowserLayoutPlan.fieldHeight

    // MARK: - Variables

    let offer: LayoutActionOffer
    let session: BrowserLayoutEditorSession
    let takesChanges: Bool
    /// How tall the strip at the top of the scrolling place is that the
    /// tile's section has its title in.
    let titleHeight: CGFloat

    @State private var isHovering = false

    private var part: BrowserLayoutPart { BrowserLayoutPart(offer.command) }
    private var isPlaced: Bool { offer.placedID != nil }

    /// The plate's shape, the canvas's.
    private var plate: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserLayoutPlan.plateRadius, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(spacing: BrowserLayoutEditorComponentTile.gap) {
            Image(systemName: part.symbol)
                .font(.system(size: Self.symbolSize, weight: .medium))
                .frame(width: BrowserLayoutGrid.standard.span(1), height: BrowserLayoutPlan.fieldHeight)
                .background { plate.fill(isHovering ? CrestColor.hover : CrestColor.chromeSurface) }
                .overlay(alignment: .topTrailing) {
                    if isPlaced {
                        BrowserLayoutEditorBadge(symbol: "checkmark")
                            .offset(x: BrowserLayoutEditorTray.badgeReach, y: -BrowserLayoutEditorTray.badgeReach)
                    }
                }
            // A long name takes a second line, whose room every tile keeps.
            Text(part.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isPlaced ? .secondary : .primary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, BrowserLayoutEditorTray.badgeReach)
        .modifier(BrowserLayoutEditorTitleCut(titleHeight: titleHeight, plateFoot: Self.plateFoot, grip: grip))
        .animation(CrestMotion.hover, value: isHovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(part.title))
        .accessibilityValue(isPlaced ? Text("In the layout") : Text(""))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { press() }
        .commandHelp(offer.command, titled: String(localized: part.title))
    }

    private var grip: BrowserLayoutEditorTileGrip {
        BrowserLayoutEditorTileGrip(
            part: part, lifts: takesChanges && !isPlaced, session: session,
            click: press, hoverChanged: { isHovering = $0 })
    }

    // MARK: - Actions - Pressing

    /// Picks the button that already runs the action, or else adds one while
    /// the layout takes changes.
    private func press() {
        if let placed = offer.placedID {
            session.pick(placed)
        } else if takesChanges {
            session.add(part)
        }
    }
}

/// Cuts a tile off where its section's title begins, and fades it in below the
/// cut, as the tray fades where it scrolls on. Its grip takes only what is left.
/// The cut moves with each step of a scroll, so it is kept here, where moving
/// it leaves the tile itself alone.
private struct BrowserLayoutEditorTitleCut: ViewModifier {
    // MARK: - Static Variables

    /// The most of the tile that fades, less while less of it is cut off.
    private static let fade: CGFloat = 12

    // MARK: - Variables

    /// How tall the strip at the top of the scrolling place is that the title
    /// stands in.
    let titleHeight: CGFloat
    /// How far down the tile its plate reaches, past which it has no grip.
    let plateFoot: CGFloat
    let grip: BrowserLayoutEditorTileGrip

    /// How much of the tile, from its top, is under that strip.
    @State private var depth: CGFloat = 0

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        cut(content)
            .overlay {
                if depth < plateFoot {
                    grip.padding(.top, depth)
                }
            }
            .onGeometryChange(for: CGFloat.self) { [titleHeight] tile in
                min(tile.size.height, max(0, titleHeight - tile.frame(in: .scrollView).minY))
            } action: { depth in
                self.depth = depth
                // The pointer never leaves a grip that is taken away.
                if depth >= plateFoot { grip.hoverChanged(false) }
            }
    }

    @ViewBuilder private func cut(_ content: Content) -> some View {
        if depth > 0 {
            content.mask(alignment: .top) {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: depth)
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: min(depth, Self.fade))
                    Color.black
                }
            }
        } else {
            content
        }
    }
}
