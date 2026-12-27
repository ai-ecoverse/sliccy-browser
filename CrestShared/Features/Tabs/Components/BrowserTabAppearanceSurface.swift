import SwiftUI

// MARK: - Types

extension EnvironmentValues {
    /// The color a tab's selection lays under its content, which an icon on
    /// it has to stand out from; nil at rest, where the selection lies on the
    /// bare material, and outside a tab's surface.
    @Entry var browserTabSelectionGround: Color? = nil
}

/// Appearance only; selection, promotion and drag owners remain on the row.
///
/// Pins rest on the device's material, as the address field does. A selected
/// tab or pin lies on what the person's selected tab style draws: a sheet of
/// Crest's white paper, which takes a pin's color where the person tints
/// selected pins, or a layer of the device's material. A selected pin keeps
/// its accent edge as well.
struct BrowserTabAppearanceSurface: ViewModifier {
    // MARK: - Variables

    let appearance: TabAppearanceModel
    let accent: Color
    let isPinned: Bool
    let isSelected: Bool
    let isHovering: Bool
    /// Whether the surface draws its selected look itself. A list that moves
    /// the selection between its rows draws it under a picture of the row
    /// instead, and the picture keeps only what lies on it.
    var drawsSelection = true
    var selectionEmphasis = false
    /// A page can zoom from the background while the icon stays in the grid.
    var zoom: (id: String, namespace: Namespace.ID)? = nil
    /// The corners of a control drawn as a tab is but shaped by its own
    /// container, such as a segment of a picker's well, or nil for a row's.
    var cornerRadius: CGFloat? = nil
    /// A pin whose background the Mac sidebar places below the moving selection.
    var sidebarPin: UUID? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.deviceColorScheme) private var deviceColorScheme
    @Environment(\.sidebarLayerDepth) private var depth

    /// The scheme the device's material draws in here, whose glass a selection
    /// on the material lifts and edges, whatever scheme the surroundings read.
    private var materialScheme: ColorScheme {
        SurfaceTone.shownScheme(over: colorScheme, window: deviceColorScheme)
    }

    /// What the selection lies on. visionOS draws text in its own light over
    /// glass, never ink on paper, so there every selection lies on the
    /// material.
    private var selectedStyle: SelectedTabStyle {
        #if os(visionOS)
            .material
        #else
            appearance.selectedTabStyle
        #endif
    }

    // MARK: - Body

    func body(content: Content) -> some View {
        let fill = isPinned ? AppearanceNumber.pinFill.bounded(appearance.pinFill) : 0
        let style = isSelected ? selectedStyle : .white
        let showsSelection = isSelected && drawsSelection
        // Keep the selection ground on the icon in both paths. Its contrast
        // plate needs the color even when only the background zooms.
        let tile = content.environment(\.browserTabSelectionGround, selectionGround(style: style, fill: fill))
        #if os(macOS)
            if let sidebarPin {
                tile
                    .environment(\.colorScheme, contentScheme(style: style, showsSelection: showsSelection))
                    .anchorPreference(key: BrowserSidebarTileUnderlay.self, value: .bounds) { bounds in
                        [
                            .init(
                                id: sidebarPin, bounds: bounds, accent: accent, selected: showsSelection,
                                hovering: isHovering, emphasized: selectionEmphasis)
                        ]
                    }
            } else {
                local(tile, style: style, fill: fill, showsSelection: showsSelection)
            }
        #else
            local(tile, style: style, fill: fill, showsSelection: showsSelection)
        #endif
    }

    private func local(
        _ tile: some View, style: SelectedTabStyle, fill: Double, showsSelection: Bool
    ) -> some View {
        let radius = cornerRadius ?? BrowserSidebarMetrics.layerCornerRadius(depth: depth)
        let showsBorder = appearance.borders.bordersEveryTab || (isPinned && appearance.borders.bordersPins)
        // Each choice is read only where it shows, so a drag of the pin fill
        // or the hover tint re-renders the pins or the hovered row alone, and
        // a change to the selection's style only the selected tab and pin.
        let hover = isHovering ? AppearanceNumber.hoverFill.bounded(appearance.hoverFill) : 0
        let surface = CrestInteractiveSurfaceModifier(
            isSelected: showsSelection, selectionEmphasis: selectionEmphasis,
            isHovering: isHovering, cornerRadius: radius, isPressed: false,
            showsRestingSurface: isPinned,
            selectedBorderColor: selectedBorder(style: style, showsBorder: showsBorder),
            selectedBorderWidth: isPinned ? CrestLayout.pinnedAccentBorderWidth : 1,
            customSelectedFill: showsSelection ? selectedFill(style: style, fill: fill) : nil,
            // Hover keeps its standard weight; the setting only decides how much of
            // the accent is in it, from the neutral hover to the accent itself.
            customHoverFill: hover > 0 && !reduceTransparency
                ? Color.primary.mix(with: accent, by: hover).opacity(CrestOpacity.hover) : nil,
            customRestingFill: isPinned && fill > 0 && !reduceTransparency ? accent.opacity(fill * 0.2) : nil,
            restingBorderColor: showsBorder ? accent : .clear,
            selectionPaper: showsSelection ? paper(style: style) : nil)
        return Group {
            if let zoom {
                // The surface lies under the pin alone, so the pin takes the
                // scheme it would read in on the surface.
                tile
                    .environment(\.colorScheme, contentScheme(style: style, showsSelection: showsSelection))
                    .background {
                        Color.clear.modifier(surface)
                            .matchedTransitionSource(id: zoom.id, in: zoom.namespace)
                    }
            } else {
                tile.modifier(surface)
            }
        }
        .background {
            if showsSelection, appearance.pinGlow > 0, !reduceTransparency {
                BrowserTabSelectionGlow(
                    cornerRadius: radius,
                    color: accent.opacity(
                        AppearanceNumber.pinGlow.bounded(appearance.pinGlow) * BrowserTabSelectionGlow.strength)
                )
            }
        }
    }

    // MARK: - Actions - Drawing

    /// The scheme a pin's icon reads in where its surface is drawn apart from
    /// it: light on a sheet of paper, the material's on the material.
    private func contentScheme(style: SelectedTabStyle, showsSelection: Bool) -> ColorScheme {
        showsSelection && style.liesOnPaper ? .light : materialScheme
    }

    /// The sheet a selection in `style` lies on, or nil on the material: as
    /// opaque as the person chose, or solid where transparency is reduced.
    /// Where the person tints selected pins, a pin's sheet lies over the pin's
    /// color, its site's or, with website colors off, its accent; otherwise
    /// over the pin as it rests, the white a selected tab is.
    private func paper(style: SelectedTabStyle) -> CrestPaperSheet? {
        // The opacity is read only where paper shows it.
        guard style.liesOnPaper else { return nil }
        return style.paper(
            opacity: reduceTransparency ? 1 : appearance.selectedTabOpacity,
            ground: isPinned && appearance.tintsSelectedPins ? accent : nil)
    }

    /// What a selection wears over its sheet. A pin wears its pinned fill's
    /// accent and, tinted on paper, a wash of its color as well; a row on the
    /// material, the lift dark glass takes.
    private func selectedFill(style: SelectedTabStyle, fill: Double) -> Color? {
        guard isPinned else {
            return !style.liesOnPaper && materialScheme == .dark ? CrestColor.darkSelectionLift : nil
        }
        return selectedPinTint(style: style, fill: fill).map { accent.opacity($0) }
    }

    /// How strongly a selected pin wears its accent over its sheet, or nil
    /// where it wears none.
    private func selectedPinTint(style: SelectedTabStyle, fill: Double) -> Double? {
        guard isPinned, !reduceTransparency else { return nil }
        let tint = style.liesOnPaper && appearance.tintsSelectedPins ? CrestOpacity.selectedPinTint : 0
        // Two washes of the one accent, laid one over the other.
        let strength = 1 - (1 - tint) * (1 - fill * 0.5)
        return strength > 0 ? strength : nil
    }

    /// The color a selection lays under the surface's content, laid as the
    /// layers above draw it: the sheet of paper over the pin's color or the
    /// pin as it rests, with the accent washed over it, each laid over the
    /// one below as layers composite. Nil where the selection lays nothing of
    /// its own: at rest, and on the bare material, where an icon shows as it
    /// does on every other tab. The device's material takes its color from
    /// what lies behind it, so it counts as Crest's surface in the scheme the
    /// material draws in.
    private func selectionGround(style: SelectedTabStyle, fill: Double) -> Color? {
        guard isSelected else { return nil }
        let paper = paper(style: style)
        let tint = selectedPinTint(style: style, fill: fill)
        guard paper != nil || tint != nil else { return nil }
        let material = Self.surface(in: materialScheme)
        var selected = material
        if let paper {
            let resting =
                isPinned && fill > 0 && !reduceTransparency
                ? material.mix(with: accent, by: fill * 0.2, in: .device) : material
            selected = (paper.ground ?? resting).mix(with: Self.surface(in: .light), by: paper.opacity, in: .device)
        }
        guard let tint else { return selected }
        return selected.mix(with: accent, by: tint, in: .device)
    }

    /// Crest's surface in `scheme`: paper in the light, charcoal in the dark.
    private static func surface(in scheme: ColorScheme) -> Color {
        (scheme == .dark ? CrestBrandTheme.surfaceDarkComponents : CrestBrandTheme.surfaceLightComponents).color
    }

    /// A selected pin's edge is its accent; a selected row's is as
    /// `selectedRowEdge` says.
    private func selectedBorder(style: SelectedTabStyle, showsBorder: Bool) -> Color {
        if isPinned { return accent }
        return Self.selectedRowEdge(
            appearance: appearance, style: style, accent: accent, showsBorder: showsBorder,
            materialScheme: materialScheme, contrast: contrast)
    }

    /// The edge of a selected row's surface: its accent where the person
    /// outlines selected tabs. On paper it is its accent too where the person
    /// colors every tab's border, and otherwise the paper's own edge and
    /// shadow set it apart, with a hairline only where more contrast is asked
    /// for. On the material it is a hairline, brighter over dark glass, where
    /// the standard one disappears into a dark sidebar.
    static func selectedRowEdge(
        appearance: TabAppearanceModel, style: SelectedTabStyle, accent: Color, showsBorder: Bool,
        materialScheme: ColorScheme, contrast: ColorSchemeContrast
    ) -> Color {
        if appearance.outlinesSelectedTabs { return accent }
        guard style.liesOnPaper else {
            return materialScheme == .dark ? CrestColor.darkSelectionBorder : CrestColor.selectedBorder
        }
        if showsBorder { return accent }
        return contrast == .increased ? CrestColor.selectedBorder : .clear
    }
}
