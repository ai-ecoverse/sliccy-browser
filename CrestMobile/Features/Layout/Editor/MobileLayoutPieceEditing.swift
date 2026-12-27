import SwiftUI

/// Marks a piece of the layout while its window is being arranged: a well
/// behind each, a ring around the picked one, and the place a carried one would
/// land. It says where the piece is, for the layer over the window that takes
/// every touch, and gives VoiceOver what a finger can do. It does nothing
/// otherwise, and the piece keeps its place in the view tree either way.
struct MobileLayoutPieceEditing: ViewModifier {
    // MARK: - Static Variables

    static let cornerRadius: CGFloat = 14
    static let ringWidth: CGFloat = 2.5
    private static let wellOpacity = 0.065

    // MARK: - Variables

    let piece: LayoutPiece
    let session: MobileLayoutEditorSession
    /// The Space whose page the piece turns with, which marks it in its own
    /// colour; nil where the chrome round it says which that is.
    var space: SpaceModel?
    /// How round its well and its ring are.
    var cornerRadius = Self.cornerRadius

    @Environment(\.layoutDirection) private var direction
    @Environment(\.spaceChromeAccent) private var spaceAccent

    private var accent: Color { space?.settings.paint.primary.color ?? spaceAccent ?? CrestBrandTheme.accent }
    private var isCarried: Bool { session.carried?.piece.id == piece.id }
    private var isPicked: Bool { session.isActive && session.selection == piece.id }

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            // A held tab would otherwise lift out of its piece, its drag heard
            // by the window under the layer that takes the touches.
            .transformEnvironment(\.browserDragSourcesAreCovered) { if session.isActive { $0 = true } }
            .opacity(isCarried ? 0 : 1)
            .accessibilityHidden(session.isActive)
            .background {
                if session.isActive { well.transition(.opacity) }
            }
            .overlay {
                if isPicked { ring.transition(.opacity) }
            }
            .overlay {
                if session.isActive { spoken }
            }
            .modifier(MobileLayoutPieceFrame(piece: piece.id, session: session))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    @ViewBuilder private var well: some View {
        if isCarried {
            shape.fill(accent.opacity(MobileLayoutLanding.opacity))
        } else {
            shape.fill(.primary.opacity(Self.wellOpacity))
        }
    }

    private var ring: some View {
        shape.stroke(accent, lineWidth: Self.ringWidth)
    }

    // MARK: - Actions - Speaking

    /// The piece as VoiceOver reads it: picked with a double tap, and moved or
    /// taken out with an action.
    private var spoken: some View {
        let steps = session.steps(of: piece.id, direction: direction)
        return Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(Text(MobileLayoutPieceSummary(piece).title))
            .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { session.pick(isPicked ? nil : piece.id) }
            .accessibilityActions {
                ForEach(steps.indices, id: \.self) { index in
                    Button(steps[index].title) { session.take(steps[index], with: piece.id) }
                }
                if !piece.kind.isRequiredByTouch {
                    Button("Remove") { session.remove(piece.id) }
                }
            }
    }
}
