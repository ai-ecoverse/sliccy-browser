import SwiftUI

/// The chevron a full card shows beside Hide while its controls show, which
/// turns the deck compact, where the deck offers both looks.
struct BrowserSidebarWidgetLookChevron: View {
    // MARK: - Variables

    @Environment(\.browserSidebarWidgetShowCompact) private var showCompact
    @Environment(\.browserSidebarWidgetShowsCardControls) private var showsControls
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if showsControls, let showCompact {
                Button(action: showCompact) {
                    Image(systemName: WidgetLook.compact.chevronSymbol)
                }
                .buttonStyle(BrowserSidebarWidgetQuietControlStyle(alignment: .topTrailing))
                .accessibilityLabel(Text(WidgetLook.compact.title))
                .help(Text(WidgetLook.compact.title))
                .transition(.opacity)
            }
        }
        .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: showsControls)
    }
}
