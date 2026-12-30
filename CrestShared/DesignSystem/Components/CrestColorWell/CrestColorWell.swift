import SwiftUI

/// A circle that wears a color, one color or a gradient, and opens the color
/// popover to change it. Every color Crest lets a person pick sits in one.
struct CrestColorWell: View {
    // MARK: - Variables

    let title: LocalizedStringResource
    @Binding var fill: ColorFill
    /// The fill as the core draws it, one a person shapes, color or gradient;
    /// or nil for colors that stand apart, a fixed set such as the custom app
    /// icon's three banners, whose count and order never change. The well
    /// shows each of those as its own band, top to bottom, and names each one,
    /// and the popover leaves out minus, plus and the gradient's direction.
    let drawn: DrawnFill?
    /// How strongly grain lies over the colors, which the popover sets too;
    /// nil for a well without texture.
    var texture: Binding<Double>? = nil
    var diameter: CGFloat = 30
    /// What the colors make, which the popover shows above its wheel as they
    /// change, for colors that make something the popover would otherwise
    /// cover, such as the custom app icon; nil for none.
    var preview: ((ColorFill) -> Image)? = nil

    @State private var isOpen = false
    /// The edge of the well the popover's arrow sits on, which the platform
    /// chooses: below the well on the Mac, above or below as there is room on
    /// a phone or iPad.
    @State private var arrowEdge: Edge? = .bottom

    // MARK: - Actions - Drawing

    var body: some View {
        CrestSelectableCard(isSelected: isOpen, accessibilityLabel: Text(title), density: .swatch, tint: nil) {
            isOpen.toggle()
        } content: {
            face
                .overlay { Circle().strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline) }
                .frame(width: diameter, height: diameter)
        }
        .crestPopover(isPresented: $isOpen, arrowEdge: arrowEdge) {
            // A phone keeps the picker at the well rather than on a sheet of
            // its own, which would leave it a small card on an empty page.
            CrestColorPopover(fill: $fill, texture: texture, keepsColorsApart: drawn == nil, preview: preview)
                .presentationCompactAdaptation(.popover)
        }
        .modifier(CrestPlatformColorWellPlacement(arrowEdge: $arrowEdge))
        .accessibilityValue(spokenValue)
        .help(Text(title))
    }

    /// The fill as one, or each color as its own band, top to bottom.
    @ViewBuilder private var face: some View {
        if let drawn {
            Circle().fill(drawn.style)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(fill.colors.enumerated()), id: \.offset) { _, color in
                    Rectangle().fill(color.color)
                }
            }
            .clipShape(Circle())
        }
    }

    /// What the well wears, as VoiceOver says it: a color or a gradient, or
    /// each color by name where they stand apart.
    private var spokenValue: Text {
        guard drawn == nil else { return Text(fill.isGradient ? "Gradient" : "Color") }
        return Text(fill.colors.map { String(localized: $0.hueTitle) }.formatted(.list(type: .and)))
    }
}

#if DEBUG
    #Preview("Color wells") {
        @Previewable @State var banners = ColorFill(colors: [.sand, .indigo, .sky], kind: .linear, degrees: 90)
        let paint = SpaceHouse.crest.look.paint
        HStack(spacing: 24) {
            ForEach(SpaceWell.all, id: \.self) { well in
                CrestColorWell(
                    title: well.title, fill: .constant(paint.fill(of: well).picked), drawn: paint.fill(of: well))
            }
            CrestColorWell(title: "Colors", fill: $banners, drawn: nil)
        }
        .padding(40)
    }
#endif
