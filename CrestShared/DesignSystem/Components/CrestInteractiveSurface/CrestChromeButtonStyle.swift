import SwiftUI

/// Shared hover and press treatment for compact browser chrome controls.
struct CrestChromeButtonStyle: ButtonStyle {
    // MARK: - Variables

    /// The control's fixed size, or `nil` for a tile that takes the size its
    /// label and container give it.
    var controlSize: CGSize? = CGSize(
        width: CrestLayout.minimumHitTarget,
        height: CrestLayout.minimumHitTarget
    )
    var cornerRadius = CrestRadius.compact
    /// Draws a fixed fill at rest, for a tile that stands on its own rather
    /// than a glyph that only shows a surface under the pointer. It is a fill
    /// rather than the device's material because these tiles sit inside
    /// panels that already wear it, where material on material disappears.
    var showsRestingFill = false
    /// Draws the device's material at rest, for a control that floats on its
    /// own over the sidebar, as the pins and the address field stand on it.
    var restsOnMaterial = false
    /// Draws the surface of a control that is on, for a toggle.
    var isSelected = false
    /// How far past its surface the control takes presses on every side, for
    /// a small control that still needs a full hit target.
    var hitOutset: CGFloat = 0
    /// How far past its surface the control takes presses and shows the
    /// pointer on it on each side, for a control whose presses meet its
    /// neighbours' and reach the edges of the bar it stands in. A press lands
    /// only within a button's own bounds, so the control grows by its reach:
    /// `CrestReachingButtonStyle` gives a button's room back, and a menu
    /// gives back its own.
    var pressReach = EdgeInsets()
    /// How far past the control its surface draws on each side, for a control
    /// that shares its surface with what lies over its end. It takes neither
    /// room nor presses there.
    var surfaceReach = EdgeInsets()
    /// The color the control's glyph and title draw in while it is enabled,
    /// for a control that leads its group, or nil for the text's own color.
    var tint: Color? = nil

    // MARK: - Actions - Shapes

    /// A round control `diameter` across, such as a glyph on a card or the
    /// control that clears a field, taking presses `hitOutset` past its edge.
    static func circle(
        diameter: CGFloat = CrestLayout.minimumHitTarget,
        showsRestingFill: Bool = false,
        hitOutset: CGFloat = 0
    ) -> CrestChromeButtonStyle {
        CrestChromeButtonStyle(
            controlSize: CGSize(width: diameter, height: diameter),
            cornerRadius: diameter / 2,
            showsRestingFill: showsRestingFill,
            hitOutset: hitOutset
        )
    }

    // MARK: - Actions - Drawing

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(
                CrestChromeButtonSurface(
                    isPressed: configuration.isPressed,
                    controlSize: controlSize,
                    cornerRadius: cornerRadius,
                    showsRestingFill: showsRestingFill,
                    restsOnMaterial: restsOnMaterial,
                    isSelected: isSelected,
                    hitOutset: hitOutset,
                    pressReach: pressReach,
                    surfaceReach: surfaceReach,
                    tint: tint
                )
            )
    }
}

private struct CrestChromeButtonSurface: ViewModifier {
    let isPressed: Bool
    let controlSize: CGSize?
    let cornerRadius: CGFloat
    let showsRestingFill: Bool
    let restsOnMaterial: Bool
    let isSelected: Bool
    let hitOutset: CGFloat
    let pressReach: EdgeInsets
    let surfaceReach: EdgeInsets
    let tint: Color?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.guardsTitleBarInput) private var guardsTitleBarInput
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .foregroundStyle(
                isEnabled
                    ? tint ?? Color.primary
                    : Color.secondary.opacity(CrestOpacity.disabledGlyph)
            )
            .frame(width: controlSize?.width, height: controlSize?.height)
            .contentShape(.rect)
            .padding(surfaceReach)
            .crestInteractiveSurface(
                isSelected: isSelected,
                isHovering: isHovering && isEnabled,
                cornerRadius: cornerRadius,
                isPressed: isPressed && isEnabled,
                showsRestingSurface: restsOnMaterial
            )
            .background {
                if showsRestingFill {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.quaternary)
                }
            }
            .padding(surfaceReach.givenBack)
            .padding(pressReach)
            .contentShape(.rect)
            .onHover { isHovering = $0 }
            .padding(hitOutset)
            .contentShape(.rect)
            .background { titleBarInputGuard }
    }

    /// Keeps an enabled button's presses from moving the window it heads.
    @ViewBuilder
    private var titleBarInputGuard: some View {
        #if os(macOS)
            if guardsTitleBarInput && isEnabled {
                BrowserWindowTitleBarControlArea()
                    .accessibilityHidden(true)
            }
        #endif
    }
}

/// A chrome button that takes presses past its surface as far as `style`
/// reaches, and no more room than its surface does.
struct CrestReachingButtonStyle: PrimitiveButtonStyle {
    let style: CrestChromeButtonStyle

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(style)
            .padding(style.pressReach.givenBack)
    }
}

extension EdgeInsets {
    /// The padding that gives this much back, so what it padded takes no more
    /// room than before.
    var givenBack: EdgeInsets {
        EdgeInsets(top: -top, leading: -leading, bottom: -bottom, trailing: -trailing)
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// Whether the controls here sit under a Mac window's title bar, where each
    /// enabled button in the chrome style keeps its presses from moving the
    /// window (`BrowserWindowTitleBarControlArea`).
    @Entry var guardsTitleBarInput = false
}
