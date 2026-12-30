import SwiftUI

// MARK: - Types

/// Where a tab's favicon sits, so the row or tile drawing it can hang a status
/// badge off its corner from above its own gestures.
struct TabFaviconBoundsKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

extension EnvironmentValues {
    /// Whether a status badge has taken the corner a tab's favicon gives its
    /// engine badge, so the engine badge steps aside.
    @Entry var tabFaviconBadgeIsTaken = false

    /// Whether a status shows in place of a tab's favicon, so the favicon
    /// steps aside.
    @Entry var tabFaviconIsReplaced = false

    /// Whether the enclosing status host actually needs the favicon's anchor
    /// bounds (true only while a tab carries an active status mark).
    @Entry var tabFaviconNeedsBounds = false

    /// How a tab's favicon shows the tab's Peek, or nil while it shows none.
    @Entry var tabFaviconPeek: BrowserTabPeekLook? = nil
}

/// Shows the first status a tab's page is in, in the order the statuses list
/// them, as the person chose: beside the tab's favicon where its `anchor`
/// puts it, or in place of the favicon itself. Either way it sits above the
/// row's or tile's gestures, menu and accessibility, so pressing it only does
/// what it says: a quick second press never restores a saved page, and a
/// middle click never unloads the tab.
struct BrowserTabStatusBadgeHost: ViewModifier {
    // MARK: - Variables

    /// The tab's page, where the host can read it.
    let tab: BrowserTabStatusSource?

    /// Where the badge hangs when it sits beside the favicon.
    var anchor = BrowserTabStatusBadgeAnchor.favicon

    /// Optional precomputed marks so a row drawing both badge and surface does
    /// not evaluate `BrowserTabStatus.marks(of:)` twice per body pass.
    var precomputedMarks: [BrowserTabStatusMark]? = nil

    private var iconScale: Double { BrowserDeviceAppearanceStore.shared.tabSize }

    func body(content: Content) -> some View {
        let mark =
            if let precomputedMarks {
                precomputedMarks.first
            } else {
                tab.flatMap { BrowserTabStatus.marks(of: $0).first }
            }
        // A status ahead of the Peek's keeps its badge, and the Peek shows none.
        let peek = mark == nil || mark == .peek ? tab?.peek : nil
        let hasActiveBadge = (mark != nil || peek != nil) && tab != nil
        let replacesIcon = hasActiveBadge && BrowserDeviceAppearanceStore.shared.tabs.statusStyle.replacesIcon
        content
            .environment(\.tabFaviconBadgeIsTaken, hasActiveBadge && !replacesIcon && anchor.takesFaviconCorner)
            .environment(\.tabFaviconIsReplaced, replacesIcon && peek == nil)
            .environment(
                \.tabFaviconPeek,
                peek.map {
                    BrowserTabPeekLook(
                        peek: $0, arrangement: .shown(replacingIcon: replacesIcon),
                        tint: tab?.context.space.settings.paint.primary.color ?? .accentColor)
                }
            )
            .environment(\.tabFaviconNeedsBounds, hasActiveBadge)
            .modifier(
                BrowserTabStatusBadgeOverlay(
                    mark: mark,
                    tab: tab,
                    peek: peek,
                    anchor: anchor,
                    replacesIcon: replacesIcon,
                    iconScale: iconScale
                )
            )
    }
}

/// Collects favicon anchor bounds only when a tab carries an active status
/// mark, avoiding per-row preference collection across idle sidebar rows.
private struct BrowserTabStatusBadgeOverlay: ViewModifier {
    let mark: BrowserTabStatusMark?
    let tab: BrowserTabStatusSource?
    let peek: BrowserTabPeek?
    let anchor: BrowserTabStatusBadgeAnchor
    let replacesIcon: Bool
    let iconScale: Double

    @ViewBuilder
    func body(content: Content) -> some View {
        if let tab, mark != nil || peek != nil {
            content.overlayPreferenceValue(TabFaviconBoundsKey.self) { iconBounds in
                if let iconBounds {
                    GeometryReader { proxy in
                        let icon = proxy[iconBounds]
                        let scale = BrowserSidebarDensity(iconScale).contentScale
                        if peek != nil {
                            if let mark {
                                BrowserTabPeekControl(
                                    mark: mark, tab: tab, icon: icon, arrangement: .shown(replacingIcon: replacesIcon))
                            }
                        } else if let mark, replacesIcon {
                            BrowserTabStatusBadge(mark: mark, tab: tab, diameter: min(icon.width, icon.height))
                                .position(x: icon.midX, y: icon.midY)
                        } else if let mark {
                            let diameter = BrowserTabStatusBadge.diameter * scale
                            BrowserTabStatusBadge(mark: mark, tab: tab, diameter: diameter)
                                .position(
                                    anchor.center(
                                        icon, proxy.size, diameter, scale,
                                        BrowserSidebarMetrics.layerCornerRadius()))
                        }
                    }
                }
            }
        } else {
            content
        }
    }
}
