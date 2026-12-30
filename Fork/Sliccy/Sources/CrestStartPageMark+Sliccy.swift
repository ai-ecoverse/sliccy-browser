#if SLICCY
    import SwiftUI

    /// Sliccy Browser's mark: SLICC's cone, its scoop looking out, on an ink
    /// tile under a rim one device pixel wide. It stands in for Crest's
    /// banners wherever the design system shows the browser's own mark: the
    /// welcome, the Start Page and Getting Started.
    struct CrestStartPageMark: View {
        // MARK: - Variables

        @Environment(\.displayScale) private var displayScale

        // MARK: - Actions - Drawing

        var body: some View {
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                let tile = RoundedRectangle(
                    cornerRadius: side * CrestStartPageMarkMetrics.cornerRadiusRatio, style: .continuous)
                ZStack {
                    tile.fill(CrestBrandPalette.ink)
                    Image("SliccyMark")
                        .resizable()
                        .scaledToFit()
                        .padding(side * SliccyMarkMetrics.inset)
                    tile.strokeBorder(
                        .white.opacity(CrestOpacity.border), lineWidth: 1 / displayScale)
                }
                .frame(width: side, height: side)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
    }

    enum SliccyMarkMetrics {
        /// The room round the cone, as a share of the tile's side.
        static let inset: CGFloat = 0.06
    }

    #if DEBUG
        #Preview("Component") {
            HStack(spacing: 24) {
                CrestStartPageMark().frame(width: 128, height: 128)
                CrestStartPageMark().frame(width: 32, height: 32)
            }
            .padding()
        }
    #endif
#endif
