import AppKit
import SwiftUI

/// The joint at a corner's inner tip, where a side and a bar meet, drawn
/// like the editor's grips. Dragged along the bar, it gives the corner to
/// the bar; along the side, to the side; out toward the window's corner, a
/// corner of its own. While it is dragged it shows who it would give the
/// corner to. Clicked, it picks the corner, whose settings offer all three.
/// While a piece is dragged, it is
/// where the piece goes into the corner, which then stands on its own.
struct BrowserLayoutEditorCornerHandle: View {
    // MARK: - Static Variables

    /// The joint's diameter at rest.
    static let size: CGFloat = 14
    /// How far round the joint the pointer finds it.
    private static let reach: CGFloat = 28
    /// How far the joint is dragged before the corner changes hands.
    private static let decidingDistance: CGFloat = 12
    /// How far a drag out toward the window's corner slants, as the share
    /// of its longer leg its shorter one is, to give the corner itself.
    private static let slant: CGFloat = 0.5

    // MARK: - Variables

    let session: BrowserLayoutEditorSession
    let corner: LayoutCorner
    let owner: LayoutCornerOwner
    let give: (LayoutCornerOwner) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    /// Who the joint, while it is dragged, would give the corner to.
    @State private var pending: LayoutCornerOwner?

    /// Whether the dragged piece would land in the corner, which a piece
    /// dropped on it makes one of its own.
    private var isTargeted: Bool {
        guard let status = session.status, !status.isRefused, status.corner == corner else {
            return false
        }
        return session.shown?.corners.contains { $0.corner == corner && $0.owner.holdsPieces } == false
    }

    // MARK: - Actions - Measuring

    /// Where the joint standing at `center` takes the pointer.
    static func hitRect(at center: CGPoint) -> CGRect {
        CGRect(origin: center, size: .zero).insetBy(dx: -reach / 2, dy: -reach / 2)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let isTargeted = isTargeted
        let isOpen = isTargeted || isHovering || pending != nil || session.selected == .corner(corner)
        ZStack {
            Circle()
                .fill(isTargeted ? CrestColor.selection : CrestColor.hover)
                .overlay {
                    Circle().strokeBorder(
                        isOpen ? CrestColor.selectedBorder : CrestColor.subtleBorder, lineWidth: CrestLayout.hairline)
                }
            if isOpen {
                Image(systemName: isTargeted ? "plus" : (pending ?? owner).symbol)
                    .font(.system(size: 9, weight: .semibold))
                    .scaleEffect(x: isTargeted ? 1 : mirror.x, y: isTargeted ? 1 : mirror.y)
                    .foregroundStyle(.primary)
                    .transition(.opacity)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .scaleEffect(isOpen ? 1.6 : 1)
        .frame(width: Self.reach, height: Self.reach)
        .contentShape(Circle())
        .overlay {
            BrowserLayoutEditorPointerInput(
                cursor: .openHand, dragDistance: Self.decidingDistance,
                hover: { isHovering = $0 },
                drag: { pending = choice(for: $0) },
                dragEnd: {
                    if let pending { give(pending) }
                    pending = nil
                },
                click: { session.selected = .corner(corner) }
            )
        }
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isOpen)
        .help(Text("Drag along the bar or the sidebar to give it this corner, or outward to make it its own"))
        .accessibilityElement()
        .accessibilityLabel(Text("Corner"))
        .accessibilityValue(Text(title(of: owner)))
        .accessibilityActions {
            ForEach(LayoutCornerOwner.all, id: \.tag) { choice in
                Button(title(of: choice)) { give(choice) }
            }
        }
    }

    // MARK: - Actions - Dragging

    /// Who a drag of `translation` gives the corner to: along the bar, the
    /// bar; along the side, the side; out toward the window's corner,
    /// slanting between the two, the corner itself.
    private func choice(for translation: CGSize) -> LayoutCornerOwner {
        let across = abs(translation.width)
        let down = abs(translation.height)
        let outward = translation.width * mirror.x < 0 && translation.height * mirror.y < 0
        if outward, min(across, down) > Self.slant * max(across, down) { return .own }
        return across > down ? .bar : .side
    }

    // MARK: - Actions - Reading

    private func title(of owner: LayoutCornerOwner) -> String {
        Self.title(of: owner, at: corner)
    }

    /// What `owner` is called at `corner`: the side's and the bar's own
    /// names, or a corner of its own.
    static func title(of owner: LayoutCornerOwner, at corner: LayoutCorner) -> String {
        if owner == .side { return String(localized: corner.side.seen.title) }
        if owner == .bar { return String(localized: corner.bar.seen.title) }
        return String(localized: owner.title)
    }

    /// The owner's symbol turned to face this corner: they are drawn for
    /// the top leading one.
    private var mirror: (x: CGFloat, y: CGFloat) {
        (corner.side == .leading ? 1 : -1, corner.bar == .top ? 1 : -1)
    }
}
