#if SLICCY
    import SwiftUI

    /// The Start Page's way to the tabs on the Mac, shown once a Mac shares some.
    struct SliccyStartPageMacTabs: View {
        // MARK: - Variables

        let browser: BrowserStore
        /// The appearance the page's text reads in over the Space's colors.
        let textColorScheme: ColorScheme
        var sharing = SliccyTabSharing.shared

        @State private var isShowingTabs = false

        private var tabCount: Int { sharing.macs.reduce(0) { $0 + $1.tabCount } }

        private var title: LocalizedStringKey {
            #if os(macOS)
                tabCount == 1 ? "1 tab from SLICC" : "\(tabCount) tabs from SLICC"
            #else
                tabCount == 1 ? "1 tab on your Mac" : "\(tabCount) tabs on your Mac"
            #endif
        }

        // MARK: - Actions - Drawing

        var body: some View {
            if !browser.isPrivateBrowsing, tabCount > 0 {
                Button {
                    isShowingTabs = true
                } label: {
                    Label {
                        Text(title)
                    } icon: {
                        Image(systemName: "laptopcomputer")
                    }
                    .font(.callout.weight(.medium))
                }
                .buttonStyle(.crestSecondary)
                .accessibilityIdentifier("sliccy-mac-tabs")
                // Set inside the sheet, which reads in the window's own.
                .environment(\.colorScheme, textColorScheme)
                .sheet(isPresented: $isShowingTabs) {
                    SliccyMacTabsSheet(browser: browser)
                }
            }
        }
    }
#endif
