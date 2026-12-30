import SwiftUI

struct BrowserSpaceBannerBackground: View {
    let look: PaintedLook

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let opacity = look.paint.bannerOpacity(reducesTransparency: reduceTransparency, contrast: contrast)
        GeometryReader { geometry in
            ZStack {
                CrestColor.windowBackground
                BrowserSpaceThemeField(look: look, size: geometry.size)
                    .opacity(opacity.field)

                // The readability fade darkens the colors under light text and
                // lightens them under dark text.
                if opacity.veil > 0 {
                    (look.paint.tone(over: colorScheme).readsLight ? Color.black : Color.white)
                        .opacity(opacity.veil)
                }

                if look.look.textureStrength > 0 {
                    CrestTextureGrain(reducesTransparency: reduceTransparency)
                        .opacity(look.look.textureStrength * CrestGrainMetrics.fullOpacity)
                }
            }
            .clipped()
            .drawingGroup(opaque: true)
        }
        .accessibilityHidden(true)
    }

    /// Palette samples under the same base and readability layers as the banner.
    static func colorSamples(of paint: SpacePaint, environment: EnvironmentValues) -> [BrandColor] {
        let base = BrandColor(CrestColor.windowBackground.resolve(in: environment))
        let opacity = paint.bannerOpacity(
            reducesTransparency: environment.accessibilityReduceTransparency, contrast: environment.colorSchemeContrast)
        let ink = paint.tone(over: environment.colorScheme).readsLight ? 0.0 : 1.0
        let overlay = BrandColor(red: ink, green: ink, blue: ink)
        return paint.sidebarColors.map {
            overlay.composited(opacity: opacity.veil, over: $0.composited(opacity: opacity.field, over: base))
        }
    }
}

#if DEBUG
    #Preview("Banner and gradient") {
        HStack(spacing: 16) {
            BrowserSpaceBannerBackground(look: BrowserSpaceBrandingPreviewFixture.bannerBranding.painted)
            BrowserSpaceBannerBackground(look: BrowserSpaceBrandingPreviewFixture.gradientBranding.painted)
        }.frame(width: 500, height: 360).padding()
    }
#endif
