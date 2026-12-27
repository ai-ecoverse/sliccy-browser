import AppKit
import SwiftUI

/// The grabber on an open region's inner edge: down a side's, which a drag
/// widens or narrows into a rail, or across a bar's, which a drag gives
/// another row or takes one away. Clicked, it picks the region, whose
/// settings the editor's column shows. While it is dragged, the count of
/// columns or rows it stands at shows beside the grabber; at rest, a region
/// that hides until pointed at shows that there instead.
struct BrowserLayoutEditorRegionHandle: View {
    // MARK: - Static Variables

    /// How long the grabber runs along the edge.
    static let length: CGFloat = 32
    /// How far across the edge the handle takes the pointer.
    private static let reach: CGFloat = 16
    /// How far the count, and the mark of a region that hides, stand from
    /// the handle on the page's side.
    private static let readoutGap: CGFloat = 4
    private static let hiddenMarkGap: CGFloat = 14

    // MARK: - Variables

    let session: BrowserLayoutEditorSession
    let region: LayoutRegion
    /// How deep the region stands in the window, which a drag starts from.
    let depth: CGFloat

    @State private var isHovering = false
    @State private var isHeld = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSide: Bool { region.edge.isSide }
    private var size: CGSize { Self.hitRect(along: region.edge, at: .zero).size }
    private var isPicked: Bool { session.selected == .region(region.edge) }
    /// The drag of this edge under way, by this grabber or by the grip that
    /// opened it.
    private var drag: BrowserLayoutEdgeDrag? {
        session.edgeDrag.flatMap { $0.edge == region.edge ? $0 : nil }
    }
    /// Whether the drag has gone past where its region stops shrinking.
    private var isAtLimit: Bool { drag?.isAtFloor ?? false }
    /// The columns or rows the region stands at while it is dragged.
    private var readout: Text? {
        drag.map { drag in
            isSide
                ? Text("^[\(BrowserLayoutGrid.count(ofSide: CGFloat(drag.stop.depth))) column](inflect: true)")
                : Text("^[\(Int(drag.stop.extent)) row](inflect: true)")
        }
    }

    // MARK: - Actions - Measuring

    /// Where the handle on the inner edge of the region along `edge` takes the
    /// pointer, standing at `center`.
    static func hitRect(along edge: LayoutEdge, at center: CGPoint) -> CGRect {
        let run = length + 2 * reach
        return CGRect(origin: center, size: .zero)
            .insetBy(dx: -(edge.isSide ? reach : run) / 2, dy: -(edge.isSide ? run : reach) / 2)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutEditorGrabber(
            isVertical: isSide, length: Self.length, isHovered: isHovering,
            isHeld: isHeld || isPicked || readout != nil, isAtLimit: isAtLimit
        )
        .overlay(alignment: region.edge.innerAlignment) {
            if let readout {
                readoutChip(readout)
            } else if region.autoHides {
                Image(systemName: "eye.slash")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .offset(region.edge.inward(Self.hiddenMarkGap))
                    .help(Text("Hides until pointed at"))
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .overlay {
            BrowserLayoutEditorPointerInput(
                cursor: isSide ? .resizeLeftRight : .resizeUpDown,
                hover: { isHovering = $0 },
                drag: { translation in
                    isHeld = true
                    session.dragEdge(region.edge, by: region.edge.reach(of: translation), from: depth)
                },
                dragEnd: {
                    isHeld = false
                    session.endEdge(region.edge)
                },
                click: { session.selected = .region(region.edge) }
            )
        }
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isHovering)
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: readout == nil)
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isAtLimit)
        .help(Text(isSide ? "Drag to resize. Click for its settings." : "Drag for rows. Click for its settings."))
        .accessibilityElement()
        .accessibilityLabel(Text(region.edge.seen.title))
        .accessibilityValue(region.autoHides ? Text("Hides until pointed at") : Text("Always shown"))
        .accessibilityAdjustableAction { direction in
            session.stepEdge(region.edge, from: depth, back: direction == .decrement)
        }
        .accessibilityAction(named: Text("Hide Until Pointed At")) {
            session.setAutoHides(region.edge, !region.autoHides)
        }
    }

    /// The count, on paper like the size chip of a piece, standing clear of
    /// the grabber on the page's side.
    private func readoutChip(_ readout: Text) -> some View {
        readout
            .modifier(
                BrowserLayoutEditorReadout(ink: isAtLimit ? BrowserLayoutEditorGrabber.limit : CrestBrandPalette.ink)
            )
            // Hung from the grabber's page-side edge, it reaches onto the page.
            .frame(width: isSide ? 0 : nil, height: isSide ? nil : 0, alignment: region.edge.alignment)
            .offset(region.edge.inward(Self.readoutGap))
            .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
    }
}
