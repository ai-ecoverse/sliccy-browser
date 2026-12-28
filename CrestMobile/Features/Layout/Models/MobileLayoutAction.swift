import SwiftUI

/// What a button of a wide window's layout says and does now, wherever it is
/// drawn: in a bar, down a side, in the system's column or as a row of a More
/// menu.
@MainActor
struct MobileLayoutAction {
    // MARK: - Static Variables

    /// The commands the window runs itself. The rest go through its command
    /// list, as the palette's rows do.
    private static let own: [BrowserCommand: @MainActor (MobileLayoutPieceContext) -> MobileLayoutAction] = [
        .toggleSidebar: sidebar, .sharePage: share, .newPrivateWindow: privateBrowsing, .openSettings: settings,
        .newTab: newTab, .openLocation: location, .toggleLibrary: library, .reloadOrStop: reload,
        .showSiteControls: siteControls,
    ]

    // MARK: - Variables

    let title: LocalizedStringResource
    let symbol: String
    /// Whether a button that turns something on has it on now, or nil for one
    /// that only does something.
    var isOn: Bool?
    var isAvailable = true
    var identifier: String?
    /// Runs it from a button that lies where the frame says, or from a menu.
    let run: @MainActor (CGRect?) -> Void

    // MARK: - Initializers

    init(
        _ command: BrowserCommand, title: LocalizedStringResource? = nil, symbol: String? = nil, isOn: Bool? = nil,
        isAvailable: Bool = true, identifier: String? = nil, run: @escaping @MainActor (CGRect?) -> Void
    ) {
        self.title = title ?? command.shortTitle ?? command.title
        self.symbol = symbol ?? command.symbol
        self.isOn = isOn
        self.isAvailable = isAvailable
        self.identifier = identifier
        self.run = run
    }

    // MARK: - Actions - Finding

    /// What the button of `command` does in the window of `context`, whose
    /// command list `commands` is.
    static func of(
        _ command: BrowserCommand, in context: MobileLayoutPieceContext, commands: MobileBrowserCommandContext?
    ) -> MobileLayoutAction {
        if let own = own[command] { return own(context) }
        return MobileLayoutAction(
            command, title: MobileBrowserCommand.of(command)?.menuTitle(commands),
            isAvailable: commands?.canPerform(command) == true
        ) { _ in commands?.perform(command) }
    }

    // MARK: - Actions - The window's own

    private static func sidebar(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        let sidebar = context.model.windowLayout.current?.sidebar
        return MobileLayoutAction(
            .toggleSidebar, title: context.model.navigation.regularSidebarToggleAction.title,
            symbol: sidebar?.edge == .trailing ? "sidebar.right" : "sidebar.left", isAvailable: sidebar != nil,
            identifier: BrowserMobileAccessibilityID.sidebarToggle
        ) { _ in context.toggleSidebar() }
    }

    private static func share(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        MobileLayoutAction(.sharePage, isAvailable: context.pageActions?.activeURL != nil) {
            context.pageActions?.sharePage(from: $0)
        }
    }

    private static func privateBrowsing(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        let isOn = context.browser.isPrivateBrowsing
        return MobileLayoutAction(
            .newPrivateWindow, title: isOn ? "Leave Private Browsing" : "Private Browsing", isOn: isOn,
            identifier: BrowserMobileAccessibilityID.privateBrowsingToggle
        ) { _ in context.togglePrivateBrowsing() }
    }

    private static func settings(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        MobileLayoutAction(.openSettings, identifier: BrowserMobileAccessibilityID.spaceSettingsButton) { _ in
            context.model.openSettings()
        }
    }

    private static func newTab(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        MobileLayoutAction(.newTab, isAvailable: !context.spaceIsLocked) { _ in context.openNewTab() }
    }

    /// What the address does as a rail's search button.
    private static func location(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        MobileLayoutAction(.openLocation, isAvailable: !context.spaceIsLocked) { _ in context.openLocation() }
    }

    private static func library(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        MobileLayoutAction(.toggleLibrary, isAvailable: !context.spaceIsLocked) { _ in context.toggleLibrary() }
    }

    private static func reload(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        let port = context.navigationPort
        let isLoading = port.isLoading()
        return MobileLayoutAction(
            .reloadOrStop, title: isLoading ? "Stop" : "Reload", symbol: isLoading ? "xmark" : nil,
            isAvailable: port.hasActivePage(), identifier: BrowserMobileAccessibilityID.reloadControl
        ) { _ in port.reloadOrStop() }
    }

    /// Site Controls open from what holds the row, since a menu that closes
    /// takes its rows with it.
    private static func siteControls(in context: MobileLayoutPieceContext) -> MobileLayoutAction {
        MobileLayoutAction(
            .showSiteControls,
            isAvailable: context.openSiteControls != nil && context.pageActions?.activePage != nil
        ) { _ in context.openSiteControls?() }
    }
}
