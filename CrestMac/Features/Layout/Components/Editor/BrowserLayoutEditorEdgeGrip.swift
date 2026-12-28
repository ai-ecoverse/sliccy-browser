import SwiftUI

/// A closed edge in the editor: a grabber at the window's edge, which a
/// drag inward opens the region from, as wide as the drag reaches, or a
/// click or a piece dropped on it opens; and while a piece is dragged, the
/// band along the edge it lands in, which lights up under the piece.
struct BrowserLayoutEditorEdgeGrip: View {
    // MARK: - Static Variables

    /// How far the grabber's middle stands in from the window's edge, which
    /// the region it opens grows from. Its band starts the page's inset in.
    static let edgeInset: CGFloat = 8

    // MARK: - Variables

    let session: BrowserLayoutEditorSession
    let edge: LayoutEdge

    @State private var isHovering = false
    @State private var isHeld = false

    /// Whether a piece is being dragged, which shows the band.
    private var isDragging: Bool { session.status != nil }
    /// Whether the grip's drag holds its region open, which then stands in
    /// the grip's place.
    private var isOpening: Bool { session.edgeDrag?.edge == edge && session.opening != nil }
    /// Whether the dragged piece would land here.
    private var isTargeted: Bool { session.status?.lands(at: .openEdge(edge)) == true }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var band: RoundedRectangle {
        RoundedRectangle(cornerRadius: CrestRadius.control, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let isTargeted = isTargeted
        // The band takes the zone's own size; the grip, a turned label down
        // a side, draws over it without laying it out, so the band never
        // reaches into the tray beside it.
        ZStack {
            if isDragging {
                band
                    .fill(isTargeted ? CrestColor.selection : .primary.opacity(CrestOpacity.dropSlot))
                    .overlay {
                        if isTargeted { band.strokeBorder(CrestColor.selectedBorder, lineWidth: 1) }
                    }
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Against the window's edge.
        .overlay(alignment: edge.alignment) {
            BrowserLayoutEditorGrabber(
                isVertical: edge.isSide, length: BrowserLayoutEditorRegionHandle.length,
                isHovered: isHovering || isTargeted, isHeld: isHeld
            )
            .padding(Self.edgeInset - CrestSpacing.small - BrowserLayoutEditorGrabber.thickness / 2)
            .opacity(isOpening ? 0 : 1)
        }
        .overlay {
            if !isDragging {
                BrowserLayoutEditorPointerInput(
                    cursor: edge.isSide ? .resizeLeftRight : .resizeUpDown,
                    hover: { isHovering = $0 },
                    drag: {
                        isHeld = true
                        // The grabber stands short of the window's edge, which
                        // the region grows from.
                        session.dragEdge(
                            edge, by: edge.reach(of: $0) + Self.edgeInset, from: 0, opens: true)
                    },
                    dragEnd: {
                        isHeld = false
                        session.endEdge(edge)
                    },
                    click: { session.open(edge) }
                )
            }
        }
        .help(Text("Drag inward to open \(Text(edge.seen.title))"))
        .accessibilityElement()
        .accessibilityLabel(Text(edge.seen.title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { session.open(edge) }
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: session.status?.target)
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isHovering)
    }
}
