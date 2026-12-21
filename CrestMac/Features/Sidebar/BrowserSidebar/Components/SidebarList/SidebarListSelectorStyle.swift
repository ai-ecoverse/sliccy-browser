import SwiftUI

/// What the moving selection wears round its surface, which Core Animation
/// draws: its edge, its shadow and its glow, each as a selected row's own
/// surface draws it, or a selected pinned tile's.
struct SidebarListSelectorStyle: Equatable {
    // MARK: - Types

    struct Halo: Equatable {
        let color: Color.Resolved
        let radius: CGFloat
        let yOffset: CGFloat
    }

    // MARK: - Variables

    let edge: Color.Resolved
    let edgeWidth: CGFloat
    /// Nil where transparency is reduced.
    let shadow: Halo?
    /// Nil where the person chose no glow, or transparency is reduced.
    let glow: Halo?

    // MARK: - Initializers

    /// The style of a selected row in `context`'s Space, or of a selected
    /// pinned tile in its own `tileAccent`. Reading it observes the choices it
    /// is made from.
    @MainActor
    init(context: BrowserSidebarListContext, environment: EnvironmentValues, tileAccent: Color? = nil) {
        let appearance = BrowserDeviceAppearanceStore.shared.tabs
        let style = appearance.selectedTabStyle
        let accent = tileAccent ?? Self.accent(of: context, presentation: environment.sidebarSpacePresentation)
        let materialScheme = CrestSurfaceTone.shownScheme(
            over: environment.colorScheme, window: environment.deviceColorScheme)
        let rowEdge = BrowserTabAppearanceSurface.selectedRowEdge(
            appearance: appearance, style: style, accent: accent, showsBorder: appearance.borders == .all,
            materialScheme: materialScheme, contrast: environment.colorSchemeContrast)
        edge = (tileAccent ?? rowEdge).resolve(in: environment)
        let width = tileAccent == nil ? 1 : CrestLayout.pinnedAccentBorderWidth
        edgeWidth =
            environment.colorSchemeContrast == .increased
            ? max(CrestInteractiveSurfaceMetrics.increasedContrastBorderWidth, width) : width
        guard !environment.accessibilityReduceTransparency else {
            shadow = nil
            glow = nil
            return
        }
        shadow =
            if style.liesOnPaper {
                Halo(
                    color: CrestBrandPalette.ink.opacity(CrestOpacity.paperShadow * appearance.selectedTabOpacity)
                        .resolve(in: environment),
                    radius: CrestInteractiveSurfaceMetrics.paperShadowRadius,
                    yOffset: CrestInteractiveSurfaceMetrics.paperShadowYOffset)
            } else {
                Halo(
                    color: Color.black.opacity(CrestOpacity.interactionSelectionShadow).resolve(in: environment),
                    radius: CrestInteractiveSurfaceMetrics.selectedShadowRadius,
                    yOffset: CrestInteractiveSurfaceMetrics.selectedShadowYOffset)
            }
        let glowStrength = BrowserTabAppearance.intensity(appearance.pinGlow) * BrowserTabSelectionGlow.strength
        glow =
            glowStrength > 0
            ? Halo(
                color: accent.opacity(glowStrength).resolve(in: environment),
                radius: BrowserTabSelectionGlow.blurRadius,
                yOffset: 0) : nil
    }

    /// What the selection wears as it goes from one surface to another: each
    /// of `styles` by its share, over the shadow they all cast.
    init(blending styles: [(style: SidebarListSelectorStyle, share: CGFloat)]) {
        let first = styles[0].style
        let whole = max(styles.reduce(0) { $0 + $1.share }, .leastNormalMagnitude)
        edge = Self.blend(styles.map { ($0.style.edge, Float($0.share / whole)) })
        edgeWidth = styles.reduce(0) { $0 + $1.style.edgeWidth * $1.share / whole }
        shadow = first.shadow
        glow = first.glow.map { glow in
            Halo(
                color: Self.blend(styles.map { ($0.style.glow?.color ?? glow.color, Float($0.share / whole)) }),
                radius: glow.radius, yOffset: glow.yOffset)
        }
    }

    // MARK: - Actions - Drawing

    /// `colors` laid together, each by its share, so one that is clear adds
    /// nothing of its own to the others.
    private static func blend(_ colors: [(color: Color.Resolved, share: Float)]) -> Color.Resolved {
        let opacity = colors.reduce(0) { $0 + $1.color.opacity * $1.share }
        guard opacity > 0 else { return Color.Resolved(red: 0, green: 0, blue: 0, opacity: 0) }
        func channel(_ value: (Color.Resolved) -> Float) -> Float {
            colors.reduce(0) { $0 + value($1.color) * $1.color.opacity * $1.share } / opacity
        }
        return Color.Resolved(
            red: channel(\.red), green: channel(\.green), blue: channel(\.blue), opacity: min(1, opacity))
    }

    /// The accent a row in `context`'s Space draws its selection with.
    @MainActor
    static func accent(of context: BrowserSidebarListContext, presentation: SidebarSpacePresentation?) -> Color {
        let branding = presentation?.branding ?? context.space.settings.look
        return (BrowserDeviceAppearanceStore.shared.tabs.color ?? branding.primaryColor).color
    }
}

/// The surface the moving selection clips to its own shape: the selected
/// row's, or a selected pinned tile's, with no corners, edge or shadow of its
/// own in view.
struct SidebarListSelectorGround: View {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    /// The accent of the pinned tile the surface is, or nil for a row's.
    var tileAccent: Color? = nil

    @Environment(\.sidebarSpacePresentation) private var spacePresentation

    var body: some View {
        if tileAccent != nil {
            // As the pinned tiles lie on the Space.
            surface.modifier(SurfaceToneAppearance())
        } else {
            surface
        }
    }

    private var surface: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: BrowserDeviceAppearanceStore.shared.tabs,
                    accent: tileAccent
                        ?? SidebarListSelectorStyle.accent(of: context, presentation: spacePresentation),
                    isPinned: tileAccent != nil, isSelected: true, isHovering: false, cornerRadius: 0)
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
