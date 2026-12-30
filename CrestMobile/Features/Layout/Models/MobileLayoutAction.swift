import SwiftUI

/// What a button of a wide window's layout says and does now, wherever it is
/// drawn: in a bar, down a side, in the system's column or as a row of a More
/// menu.
@MainActor
struct MobileLayoutAction {
    // MARK: - Static Variables

    /// The buttons whose look or place the window decides. What each does goes
    /// through the window's commands, but for Site Controls, which open from
    /// what holds the button.
    private static let own:
        [BrowserCommand: @MainActor (MobileLayoutPieceContext, MobileCommandActions?) -> MobileLayoutAction] = [
            .toggleSidebar: sidebar, .newPrivateWindow: privateBrowsing, .showSiteControls: siteControls,
        ]

    /// The buttons that wait for a locked Space to open, since what they show
    /// is its own.
    private static let waitingForUnlock: Set<BrowserCommand> = [.newTab, .openLocation, .toggleLibrary]

    /// What tests find the buttons by.
    private static let identifiers: [BrowserCommand: String] = [
        .openSettings: BrowserMobileAccessibilityID.spaceSettingsButton,
        .reloadOrStop: BrowserMobileAccessibilityID.reloadControl,
    ]

    // MARK: - Variables

    let title: String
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
        _ command: BrowserCommand, title: String? = nil, symbol: String? = nil, isOn: Bool? = nil,
        isAvailable: Bool = true, identifier: String? = nil, run: @escaping @MainActor (CGRect?) -> Void
    ) {
        self.title = title ?? String(localized: command.shortTitle ?? command.title)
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
        _ command: BrowserCommand, in context: MobileLayoutPieceContext, commands: MobileCommandActions?
    ) -> MobileLayoutAction {
        if let own = own[command] { return own(context, commands) }
        let reading = commands?.reading(of: command)
        // One that stands for several, such as Reload or Stop, is named and
        // drawn as the one it runs now.
        return MobileLayoutAction(
            command, title: reading?.title ?? reading?.runs.map { String(localized: $0.shortTitle ?? $0.title) },
            symbol: reading?.runs?.symbol,
            isAvailable: reading?.canPerform == true
                && !(context.spaceIsLocked && waitingForUnlock.contains(command)),
            identifier: identifiers[command]
        ) { commands?.perform(command, from: $0) }
    }

    // MARK: - Actions - The window's own

    private static func sidebar(
        in context: MobileLayoutPieceContext, commands: MobileCommandActions?
    ) -> MobileLayoutAction {
        let sidebar = context.model.windowLayout.current?.sidebar
        return MobileLayoutAction(
            .toggleSidebar, title: String(localized: context.model.navigation.regularSidebarToggleAction.title),
            symbol: sidebar?.edge == .trailing ? "sidebar.right" : "sidebar.left", isAvailable: sidebar != nil,
            identifier: BrowserMobileAccessibilityID.sidebarToggle
        ) { _ in commands?.perform(.toggleSidebar) }
    }

    private static func privateBrowsing(
        in context: MobileLayoutPieceContext, commands: MobileCommandActions?
    ) -> MobileLayoutAction {
        MobileLayoutAction(
            .newPrivateWindow, title: commands?.reading(of: .newPrivateWindow)?.title,
            isOn: context.browser.isPrivateBrowsing, identifier: BrowserMobileAccessibilityID.privateBrowsingToggle
        ) { _ in commands?.perform(.newPrivateWindow) }
    }

    /// Site Controls open from what holds the row, since a menu that closes
    /// takes its rows with it.
    private static func siteControls(
        in context: MobileLayoutPieceContext, commands: MobileCommandActions?
    ) -> MobileLayoutAction {
        MobileLayoutAction(
            .showSiteControls,
            isAvailable: context.openSiteControls != nil && context.pageActions?.activePage != nil
        ) { _ in context.openSiteControls?() }
    }
}
