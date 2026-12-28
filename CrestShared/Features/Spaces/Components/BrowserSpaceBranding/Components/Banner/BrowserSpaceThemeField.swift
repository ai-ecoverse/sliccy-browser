import SwiftUI

/// A Space's sidebar field: its banner in the palette's fills, or its colors
/// as one gradient, which its Background then is.
struct BrowserSpaceThemeField: View {
    let look: PaintedLook
    let size: CGSize

    @ViewBuilder
    var body: some View {
        switch look.look.themeMode.kind {
        case .banner:
            BrowserSpaceBannerField(
                pattern: look.look.bannerPattern, fills: look.paint.slots.map(\.style), size: size)
        case .gradient:
            Rectangle().fill(look.paint.fill(of: .background).style)
        }
    }
}
