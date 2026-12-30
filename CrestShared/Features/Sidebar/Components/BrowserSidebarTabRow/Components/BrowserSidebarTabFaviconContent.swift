import SwiftUI

/// A tab row's favicon, in whatever column the shell reserves for it.
struct BrowserSidebarTabFaviconContent: View {
    let tab: TabStateModel
    let favicons: FaviconAssets
    let profileID: UUID
    let metrics: BrowserSidebarTabRowMetrics
    /// Whether the icon carries the row's selection, which is the one state
    /// that earns full-strength ink.
    var isProminent = false
    var isLoaded = true
    let iconScale: Double

    @Environment(\.tabFaviconIsReplaced) private var isReplaced
    @Environment(\.tabFaviconNeedsBounds) private var needsBounds

    /// The size the favicon is drawn at, at the person's density.
    private var size: CGFloat { TabFaviconMetrics.defaultSize * BrowserSidebarDensity(iconScale).contentScale }

    var body: some View {
        TabFaviconView(
            subject: BrowserTabFaviconSubject(tab: tab, image: favicons.icon(of: tab.id)),
            profileID: profileID,
            size: size
        )
        .opacity(isReplaced ? 0 : 1)
        .browserTabResidency(isLoaded: isLoaded)
        .modifier(BrowserTabPeekIcon(size: size))
        .overlay(alignment: .bottomTrailing) {
            if isLoaded {
                TabEngineBadge(tabID: tab.id, scale: BrowserSidebarDensity(iconScale).contentScale)
            }
        }
        .modifier(BrowserTabFaviconBoundsPreference(isEnabled: needsBounds))
        .modifier(BrowserSidebarTabFaviconColumn(slot: metrics.faviconSlot))
        .foregroundStyle(isProminent ? .primary : .secondary)
    }
}

private struct BrowserTabFaviconBoundsPreference: ViewModifier {
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.anchorPreference(key: TabFaviconBoundsKey.self, value: .bounds) { $0 }
        } else {
            content
        }
    }
}

/// Holds the favicon in a fixed column and sizes the symbol a tab falls back
/// to, where the shell asks for one.
private struct BrowserSidebarTabFaviconColumn: ViewModifier {
    let slot: BrowserSidebarTabFaviconSlot?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let slot {
            content
                .font(.system(size: slot.glyphSize, weight: slot.glyphWeight))
                .frame(width: slot.width)
                .opacity(slot == .hidden ? 0 : 1)
        } else {
            content
        }
    }
}
