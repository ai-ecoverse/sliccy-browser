#if SLICCY
    import SwiftUI

    /// Sliccy Browser's app icon as the Home Screen draws it. The build has
    /// one icon, `SliccyIcon`, which ships a rendering of itself as
    /// `SliccyPreview`, already cut to the icon's rounded square.
    struct BrowserPlatformAppIcon: View {
        // MARK: - Variables

        /// An alternate icon's name, which the build never has.
        let name: String?

        var body: some View {
            Image("SliccyPreview")
                .resizable()
                .scaledToFit()
        }
    }
#endif
