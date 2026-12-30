import SwiftUI

struct MobileCompactStartPageToolbar: View {
    // MARK: - Variables

    let showTabViewer: () -> Void

    // MARK: - Actions - Drawing

    var body: some View {
        HStack {
            Spacer()

            GlassEffectContainer(spacing: 0) {
                MobileCompactIconButton(
                    title: "Tabs",
                    systemImage: "square.on.square",
                    action: showTabViewer
                )
                .accessibilityIdentifier(BrowserMobileAccessibilityID.tabViewerButton)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: MobileBrowserDetailView.TabsButtonFrame.self, value: proxy.frame(in: .global))
                    }
                }
            }
        }
        .padding(
            .horizontal,
            MobileBrowserChromeLayout.compactToolbarHorizontalPadding
        )
        .padding(
            .vertical,
            MobileBrowserChromeLayout.compactToolbarVerticalPadding
        )
    }
}

#if DEBUG
    #Preview("Component") {
        MobileCompactStartPageToolbar(showTabViewer: {}).frame(width: 390).padding()
    }
#endif
