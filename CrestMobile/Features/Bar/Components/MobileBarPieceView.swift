import SwiftUI

/// Where a piece of the bar stands, which says how large it draws and on what.
enum MobileBarPlace {
    /// Beside the address, on a run's glass.
    case row
    /// Inside the address, at one of its ends.
    case address
    /// In a column of the bar's own beside the page.
    case column
    /// In a toolbar the system draws.
    case toolbar

    // MARK: - Variables

    /// Whether the system draws the button, from its label.
    var isToolbar: Bool { self == .toolbar }

    var controlSize: CGSize {
        switch self {
        case .address: MobileCompactAddressBarLayout.pageActionsControlSize
        case .row, .column, .toolbar:
            CGSize(width: CrestLayout.glassIconButtonDiameter, height: CrestLayout.glassIconButtonDiameter)
        }
    }
}

/// One piece of the bar as a button: what it shows and does, drawn for the
/// place it stands in.
struct MobileBarPieceView: View {
    // MARK: - Static Variables

    /// Where the new downloads badge sits over the glyph's top trailing
    /// corner, as it does over Site's.
    private static let badgeOffset = CGSize(width: 9, height: -7)

    // MARK: - Variables

    let piece: BarPiece
    let context: MobileBarContext
    let place: MobileBarPlace

    @Environment(\.customizeLayout) private var customizeLayout
    @Environment(\.mobileBrowserCommandContext) private var commands
    /// Where the button sits in the window, which the share sheet points at.
    @State private var frame: CGRect?

    private var browser: BrowserStore { context.browser }
    private var pageActions: MobileSelectedPageActionPort? { context.pageActions }
    /// Whether the bar is being arranged: its buttons are pieces to move then,
    /// and none looks out of use.
    private var isArranging: Bool { context.bar.editing.isActive }

    var body: some View {
        switch MobileBarPieceRole(piece.view) {
        case .address: EmptyView()
        case .historyStep: historyStep.modifier(look)
        case .tabs: tabs.modifier(look)
        case .spaces: spaces.modifier(look)
        // These two draw themselves at the size the place gives them.
        case .site: site
        case .reload: reload
        case .newTab: newTab.modifier(look)
        case .share: share.modifier(look)
        case .library: library.modifier(look)
        case .privateBrowsing: privateBrowsing.modifier(look)
        case .command: command.modifier(look)
        }
    }

    // MARK: - Actions - Drawing the page's buttons

    @ViewBuilder private var historyStep: some View {
        let port = context.historyPort
        let directions = [BrowserSidebarNavigationControl.back, .forward]
        if let direction = directions.first(where: { $0.command == piece.command }) {
            if place.isToolbar {
                MobileHistoryToolbarControl(direction: direction, port: port)
            } else {
                Button(piece.title, systemImage: piece.symbol) { direction.navigate(port) }
                    .disabled(!direction.isAvailable(port) && !isArranging)
                    .contextMenu {
                        BrowserNavigationHistoryMenu(
                            items: direction.history(port),
                            emptyTitle: direction.emptyHistoryTitle,
                            action: { direction.navigateToItem(port, $0) },
                            showFullHistory: port.showHistory
                        )
                        .tint(.primary)
                    }
                    .accessibilityIdentifier(direction.accessibilityIdentifier)
            }
        }
    }

    @ViewBuilder private var site: some View {
        if let pageActions, pageActions.isAvailable {
            MobilePageActionsMenu(
                browser: browser,
                pages: pageActions,
                systemImage: "ellipsis.circle",
                downloadsAccess: context.siteDownloads,
                hideToolbar: context.hideToolbar,
                controlSize: place.controlSize,
                isToolbarItem: place.isToolbar
            )
        } else {
            Button("Page Actions", systemImage: "ellipsis.circle") {}
                .disabled(!isArranging)
                .modifier(look)
        }
    }

    @ViewBuilder private var reload: some View {
        let isLoading = pageActions?.activePage?.live.isLoading == true
        let isAvailable = pageActions?.isAvailable == true || isArranging
        if place.isToolbar {
            // A system button, which the bar can stand on end; the reload
            // control is a custom view the bar keeps horizontal.
            Button(isLoading ? "Stop" : "Reload", systemImage: isLoading ? "xmark" : piece.symbol) {
                context.run { pageActions?.reloadOrStop() }
            }
            .disabled(!isAvailable)
            .accessibilityIdentifier(BrowserMobileAccessibilityID.reloadControl)
        } else {
            BrowserReloadControl(
                isLoading: isLoading,
                isDeveloperMode: place == .address && pageActions?.activeURL?.isLocalDevelopmentAddress == true,
                reloadOrStop: { pageActions?.reloadOrStop() },
                reload: { pageActions?.reload() },
                reloadFromOrigin: { pageActions?.reloadFromOrigin() },
                clearCookiesAndReload: { await pageActions?.clearSiteData(.siteData) },
                isEnabled: isAvailable,
                reloadControlSize: place.controlSize,
                menuControlSize: MobileCompactAddressBarLayout.reloadMenuControlSize
            )
            .buttonStyle(.plain)
        }
    }

    private var share: some View {
        MobileBarButton(customize: customize) {
            context.run { pageActions?.sharePage(from: place.isToolbar ? nil : frame) }
        } label: {
            Label(BrowserCommand.sharePage.title, systemImage: piece.symbol)
        }
        .disabled(pageActions?.activeURL == nil && !isArranging)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: {
            frame = $0
        }
    }

    /// A button that only runs its command, as the palette would.
    @ViewBuilder private var command: some View {
        if let command = piece.command {
            MobileBarButton(customize: customize) {
                context.run { commands?.perform(command) }
            } label: {
                Label {
                    Text(MobileBrowserCommand.of(command)?.menuTitle(commands) ?? command.title)
                } icon: {
                    Image(systemName: piece.symbol)
                        .overlay(alignment: .topTrailing) { downloadsBadge }
                }
            }
            .disabled(commands?.canPerform(command) != true && !isArranging)
            .badge(place.isToolbar ? newDownloads?.newItemCount ?? 0 : 0)
        }
    }

    // MARK: - Actions - Drawing the window's buttons

    private var tabs: some View {
        MobileBarButton(customize: customize) {
            context.run(context.showTabViewer)
        } label: {
            Label(piece.title, systemImage: piece.symbol)
        }
        .accessibilityIdentifier(BrowserMobileAccessibilityID.tabViewerButton)
    }

    private var spaces: some View {
        MobileBarSpacesMenu(piece: piece, context: context)
    }

    @ViewBuilder private var newTab: some View {
        let button = MobileSpaceNewTabButton(
            browser: browser, spaceAccess: context.spaceAccess,
            openNewTab: { context.run(context.beginNewTab) },
            reopen: { tabID, space in context.run { context.reopenClosedTab(tabID, space) } },
            showArchive: { context.run(context.showArchive) }
        )
        if place.isToolbar {
            // The button is a toolbar item here, while the chrome still draws
            // the Space's controls.
            button.environment(\.mobileBrowserControlPlacement, .sideToolbar)
        } else {
            button
        }
    }

    private var library: some View {
        MobileBarButton(customize: customize) {
            context.run(context.window.openLibrary)
        } label: {
            Label(piece.title, systemImage: piece.symbol)
        }
    }

    private var privateBrowsing: some View {
        let isOn = browser.isPrivateBrowsing
        return MobileBarButton(customize: customize) {
            context.run(context.window.togglePrivateBrowsing)
        } label: {
            Label {
                Text(isOn ? "Leave Private Browsing" : "Private Browsing")
            } icon: {
                Image(systemName: piece.symbol)
                    .foregroundStyle(isOn ? AnyShapeStyle(accent) : AnyShapeStyle(.foreground))
            }
        }
        .accessibilityValue(isOn ? "On" : "Off")
    }

    // MARK: - Actions - Drawing what buttons share

    private var look: MobileBarButtonLook { MobileBarButtonLook(place: place) }

    private var accent: Color {
        browser.shownSpace?.settings.paint.primary.color ?? CrestBrandTheme.accent
    }

    /// The downloads nobody has looked at, on the button that opens them.
    private var newDownloads: MobileDownloadsMenuAccess? {
        guard piece == .downloads, let downloads = context.downloads, downloads.newItemCount > 0 else { return nil }
        return downloads
    }

    @ViewBuilder private var downloadsBadge: some View {
        if !place.isToolbar, let newDownloads {
            BrowserUtilityNotificationBadge(
                count: newDownloads.newItemCount, tint: CrestBrandTheme.accent, progress: newDownloads.activeProgress
            )
            .offset(Self.badgeOffset)
        }
    }

    /// What a held button with no menu of its own offers. A toolbar's buttons
    /// go without.
    private var customize: MobileCustomizeLayoutAction? { place.isToolbar ? nil : customizeLayout }
}

/// How a button draws where it stands: on its run's glass, small inside the
/// address, or as the system's toolbar has it.
private struct MobileBarButtonLook: ViewModifier {
    let place: MobileBarPlace

    func body(content: Content) -> some View {
        switch place {
        case .toolbar:
            content
        case .address:
            content
                .labelStyle(.iconOnly)
                .font(CrestTypography.compactControlGlyph)
                .buttonStyle(CrestChromeButtonStyle(controlSize: place.controlSize, tint: .secondary))
        case .row, .column:
            content
                .labelStyle(.iconOnly)
                .buttonStyle(CrestGlassButtonStyle(wearsGlass: false))
        }
    }
}

/// A button of the bar that does one thing. Held, it offers to change the bar
/// from a menu that grows out of it: a context menu would lift the button into
/// the safe area, away from a bar that stands past it.
private struct MobileBarButton<Title: View>: View {
    let customize: MobileCustomizeLayoutAction?
    let action: () -> Void
    @ViewBuilder let label: Title

    var body: some View {
        if let customize {
            Menu {
                Button("Customize Toolbar", systemImage: BrowserCommand.customizeLayout.symbol) { customize() }
                    .crestMenuActionLabelStyle()
            } label: {
                label
            } primaryAction: {
                action()
            }
            .menuStyle(.button)
        } else {
            Button(action: action) { label }
        }
    }
}
