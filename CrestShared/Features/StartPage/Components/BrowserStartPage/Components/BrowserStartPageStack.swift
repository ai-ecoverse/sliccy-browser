import SwiftUI

/// The start page's column: the header, then the palette.
struct BrowserStartPageStack: View {
    let page: BrowserStartPage
    /// How wide the page is, where that is known.
    var width: CGFloat?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: page.layout.spacing) {
            BrowserStartPageHeader(
                isPrivateBrowsing: page.isPrivateBrowsing,
                layout: page.layout,
                colorScheme: page.headerColorScheme
            )
            // Nothing in the header takes a tap, so one there reaches the page.
            .allowsHitTesting(false)
            BrowserStartPageCommandPalette(page: page)
                // The palette is material over the page's backdrop, so it reads
                // in the material color over the scheme its title reads in.
                .environment(
                    \.colorScheme,
                    SurfaceTone.shownScheme(over: page.headerColorScheme ?? colorScheme, window: colorScheme))
            #if SLICCY && !os(macOS)
                // Sliccy Browser's way to the tabs Sliccy shares from the Mac.
                SliccyStartPageMacTabs(
                    browser: page.browser, textColorScheme: page.headerColorScheme ?? colorScheme)
            #endif
        }
        .padding(.horizontal, page.layout.padding(in: width))
        .padding(.vertical, page.layout.verticalPadding)
        .frame(maxWidth: page.layout.maximumWidth)
    }
}
