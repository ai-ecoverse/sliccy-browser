import SwiftUI

/// How far a surface stands off what lies under it, drawn as the shadow it
/// casts: the shadow's color and opacity, how soft it is, where it falls, and
/// whether it stays when the person reduces transparency. A surface that
/// floats over the page turns opaque then and keeps only its edge, so its
/// shadow goes with the translucency. The core's `DesignElevation` holds the
/// values.
///
/// Cast one with `crestElevation(_:)`.
struct CrestElevation: Hashable, Sendable {
    // MARK: - Static Variables

    /// A control standing just off its ground, such as the primary button's
    /// pill, a setup step at rest or an icon tile.
    static let control = CrestElevation(.control)
    /// A small item held above its ground, such as a Space being reordered,
    /// the setup step that is open, or a download on its way to its list.
    static let lifted = CrestElevation(.lifted)
    /// A handle on a color track or dial, standing off the color under it.
    static let handle = CrestElevation(.handle)
    /// A handle the person is holding.
    static let heldHandle = CrestElevation(.heldHandle)
    /// A card resting in the sidebar, such as a widget.
    static let card = CrestElevation(.card)
    /// A panel, flyout, bar or notice floating over the page or the canvas
    /// under it.
    static let panel = CrestElevation(.panel)
    /// An item the person drags.
    static let dragged = CrestElevation(.dragged)
    /// The page card, lifted off the window around it.
    static let page = CrestElevation(.page)
    /// A page floating over the whole window, such as a Peek.
    static let floatingPage = CrestElevation(.floatingPage)
    /// The sidebar floating over the page while it is hidden, its shadow
    /// falling across the page beside it.
    static let floatingSidebar = CrestElevation(.floatingSidebar)
    /// A window shown on its own over the room, such as setup's live window.
    static let window = CrestElevation(.window)
    /// A piece the person lifts off the layout editor's canvas.
    static let liftedPiece = CrestElevation(.liftedPiece)
    /// A grabber on an edge a drag moves, reading on a Space's colors and on
    /// the page alike.
    static let grabber = CrestElevation(.grabber)

    // MARK: - Variables

    let color: Color
    let opacity: Double
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat
    /// Whether the shadow stays when the person reduces transparency.
    let staysUnderReducedTransparency: Bool

    // MARK: - Initializers

    private init(_ role: DesignElevation) {
        color = role.color.color
        opacity = role.opacity
        radius = CGFloat(role.radius)
        x = CGFloat(role.x)
        y = CGFloat(role.y)
        staysUnderReducedTransparency = role.staysUnderReducedTransparency
    }

    // MARK: - Actions - Drawing

    /// The shadow's color, at `scale` of its strength, or clear where
    /// reduced transparency takes it away.
    func shadowColor(scale: Double, reducingTransparency: Bool) -> Color {
        let isShown = staysUnderReducedTransparency || !reducingTransparency
        return color.opacity(isShown ? opacity * scale : 0)
    }
}
