import SwiftUI

/// The New Tab button. Held, it lists the tabs the shown Space closed last,
/// which it reopens, and the way to the Archive that keeps the rest: a menu
/// with a primary action, as the Library button is, so a tap still opens a new
/// tab at once. A system toolbar out of room folds the button into its overflow
/// menu, where only the list opens, so there the list starts with New Tab.
///
/// It reads the Space's archive itself, so a tab that closes redraws the
/// button and not the bar that holds it.
struct MobileSpaceNewTabButton: View {
    // MARK: - Types

    /// A closed tab as its row lists it.
    private struct ClosedTab: Identifiable {
        let id: UUID
        /// The Space that closed it, as it stood when the list was made.
        let space: BrowserSpaceRuntimeAssignment
        let title: String
        let icon: BrowserTabFaviconSubject
        let iconRequest: BrowserFaviconRenderRequest

        /// The symbol the row wears while it has no icon drawn.
        var symbol: String { icon.nativeContent == nil ? TabIconMode.webSymbol : icon.symbol }
    }

    // MARK: - Static Variables

    private static let iconSize = TabFaviconMetrics.defaultSize

    // MARK: - Variables

    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController
    let openNewTab: () -> Void
    /// Reopens an archived tab of a Space and shows its page.
    let reopen: (UUID, BrowserSpaceRuntimeAssignment) -> Void
    let showArchive: () -> Void
    /// The rows the menu ends with where the button is a piece of the window's
    /// own layout, or nil. Private browsing stands over them, since that layout
    /// may have no button for it.
    var ending: MobileLayoutMenuEnding?

    @Environment(\.displayScale) private var displayScale
    @Environment(\.mobileBrowserControlPlacement) private var placement
    /// The icons drawn for the rows, kept as long as the button is: a menu
    /// knows an image by its identity, and could show one drawn where a freed
    /// one was as that one.
    @State private var icons: [BrowserFaviconTaskIdentity: Image] = [:]

    var body: some View {
        let closedTabs = closedTabs
        Menu {
            Group {
                if placement.movesControlsToToolbar {
                    Section {
                        Button(BrowserCommand.newTab, action: openNewTab)
                    }
                }
                if closedTabs.isEmpty {
                    Label("No Recently Closed Tabs", systemImage: "clock")
                } else {
                    Section("Recently Closed") {
                        ForEach(closedTabs) { tab in
                            Button {
                                reopen(tab.id, tab.space)
                            } label: {
                                Label {
                                    Text(tab.title)
                                } icon: {
                                    icon(of: tab)
                                }
                            }
                        }
                    }
                }
                Section {
                    Button(BrowserCommand.showArchive, action: showArchive)
                }
                if let ending {
                    Section {
                        MobileLayoutButton(command: .newPrivateWindow, form: .menu, context: ending.context)
                    }
                    ending
                } else {
                    MobileWindowCustomizeMenuRow()
                }
            }
            .crestMenuActionLabelStyle()
        } label: {
            MobileSpaceUtilityButtonLabel(title: "New Tab", systemImage: "plus")
        } primaryAction: {
            openNewTab()
        }
        .menuStyle(.button)
        .foregroundStyle(.primary)
        .commandHelp(.newTab)
        .accessibilityLabel("New Tab")
        .accessibilityIdentifier(BrowserMobileAccessibilityID.sidebarNewTab)
        .task(id: closedTabs.map(\.iconRequest.identity)) { await drawIcons(of: closedTabs) }
    }

    @ViewBuilder private func icon(of tab: ClosedTab) -> some View {
        if let drawn = icons[tab.iconRequest.identity] {
            drawn.renderingMode(.original)
        } else {
            Image(systemName: tab.symbol)
        }
    }

    // MARK: - Actions - Reading

    /// The tabs the shown Space closed last, newest first, as the core lists
    /// them; none while it is locked. The answer is a value, so this observes
    /// the archive it was made from.
    private var closedTabs: [ClosedTab] {
        guard let space = browser.shownSpace, !spaceAccess.isLocked(space) else { return [] }
        _ = space.archive.revision
        let closed = RecentlyClosedTabs(workspaceID: browser.family.workspaceID, spaceID: space.id)
        return ((try? browser.core.query(closed)) ?? []).map { archived in
            let icon = BrowserTabFaviconSubject(
                tab: archived.tab, image: browser.core.state.favicons.icon(of: archived.tab.id))
            return ClosedTab(
                id: archived.tab.id, space: BrowserSpaceRuntimeAssignment(space: space),
                title: archived.tab.shownTitle, icon: icon,
                // Without a profile the request never fetches an icon, so a
                // tab that closes sends nothing to its site.
                iconRequest: icon.renderRequest(
                    profileID: nil, maximumPixelSize: TabFaviconMetrics.maximumDecodedPixelSize(for: Self.iconSize)))
        }
    }

    // MARK: - Actions - Drawing

    /// Draws the rows' icons before the list opens, since nothing loads inside
    /// a menu.
    private func drawIcons(of tabs: [ClosedTab]) async {
        for tab in tabs where icons[tab.iconRequest.identity] == nil {
            let drawn = await drawIcon(of: tab)
            guard !Task.isCancelled else { return }
            icons[tab.iconRequest.identity] = drawn
        }
    }

    /// The icon `tab` wears as its row in the sidebar drew it, at the size a
    /// menu shows it, since a menu flattens its rows to images and text. Nil
    /// for a tab whose symbol the menu draws itself.
    private func drawIcon(of tab: ClosedTab) async -> Image? {
        let identity = tab.iconRequest.identity
        let site = await BrowserFaviconRenderLoader.decode(tab.iconRequest).map {
            BrowserFaviconRenderedImage(
                requestIdentity: identity, image: Image(decorative: $0, scale: TabFaviconMetrics.renderedImageScale))
        }
        guard site != nil || tab.icon.emoji != nil else { return nil }
        let renderer = ImageRenderer(
            content: TabFaviconContent(
                subject: tab.icon, size: Self.iconSize, requestIdentity: identity, renderedImage: site
            )
            .frame(width: Self.iconSize, height: Self.iconSize))
        renderer.scale = displayScale
        return renderer.cgImage.map { Image(decorative: $0, scale: displayScale) }
    }
}

#if DEBUG
    #Preview("Component") {
        MobileSpaceNewTabButton(
            browser: BrowserUtilityListPreviewFixture.historyBrowser, spaceAccess: BrowserSpaceAccessController(),
            openNewTab: {}, reopen: { _, _ in }, showArchive: {}
        )
        .padding()
    }
#endif
