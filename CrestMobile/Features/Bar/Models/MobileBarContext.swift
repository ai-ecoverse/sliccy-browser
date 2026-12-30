import Foundation

/// What a window's bar acts on: the page it shows, the window's Spaces and
/// downloads, and what its buttons open.
@MainActor
struct MobileBarContext {
    // MARK: - Types

    /// The window a bar stands in: its bar, and what the bar's buttons open
    /// there that no page answers.
    struct Window {
        let bar: MobileBarModel
        let openLibrary: () -> Void
        let togglePrivateBrowsing: () -> Void
        let selectSpace: (UUID) -> Void
        let addSpace: () -> Void
    }

    // MARK: - Variables

    let window: Window
    /// What the window has room for of its bar.
    let fitted: BarFitted
    /// Whether the buttons in the closed iPhone Duo's column are on screen.
    let showsColumn: Bool
    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController
    let pageActions: MobileSelectedPageActionPort?
    /// The Space's downloads, or nil while it is locked.
    let downloads: MobileDownloadsMenuAccess?
    let showTabViewer: () -> Void
    let showHistory: () -> Void
    let beginNewTab: () -> Void
    /// Hides the bar from Site Controls, or nil where the bar can't hide.
    let hideToolbar: (() -> Void)?
    let reopenClosedTab: (UUID, BrowserSpaceRuntimeAssignment) -> Void
    let showArchive: () -> Void
    /// Clears the way for what a button is about to do, as the closed iPhone
    /// Duo's tools do by going away first.
    private(set) var clearsTheWay: () -> Void = {}

    var bar: MobileBarModel { window.bar }

    /// The buttons beside the address that lead to other tabs, and those that
    /// act on the page, which toolbars of the system's keep apart.
    var tabPieces: [BarPiece] { rowPieces.filter(Self.leadsToTabs) }
    var pagePieces: [BarPiece] { rowPieces.filter { !Self.leadsToTabs($0) } }

    private var rowPieces: [BarPiece] { fitted.before + fitted.after }

    /// What stands at the address's start. Site comes in there while a
    /// request or a blocked pop-up waits in it and it shows nowhere else.
    var lead: BarPiece? { siteWaits && !shows(.site) ? .site : fitted.lead }

    /// Whether what stands there is of use before there is a page.
    var leadWorksWithoutPage: Bool { lead.map { $0 != .site } ?? false }

    /// The downloads Site speaks of. Downloads counts the new ones itself
    /// where it shows.
    var siteDownloads: MobileDownloadsMenuAccess? {
        guard shows(.downloads), let downloads else { return downloads }
        return MobileDownloadsMenuAccess(newItemCount: 0, activeProgress: nil, open: downloads.open)
    }

    private var siteWaits: Bool {
        pageActions?.activePage?.sitePermissionRequests.current != nil || pageActions?.blockedPopupNotice != nil
    }

    /// The history and the loading of the page the window's `commands` act on.
    func navigationPort(running commands: MobileCommandActions?) -> BrowserSidebarNavigationPort {
        BrowserSidebarNavigationPort(commands: commands, browser: browser, showHistory: { run(showHistory) })
    }

    /// Opens the tab list from the address, or nil where a button on screen
    /// already does, or while the bar is being arranged.
    var showTabsFromAddress: (() -> Void)? {
        shows(.tabs) || bar.editing.isActive ? nil : { run(showTabViewer) }
    }

    // MARK: - Actions

    /// The same buttons, each clearing the way with `action` first.
    func clearingTheWay(by action: @escaping () -> Void) -> MobileBarContext {
        var context = self
        context.clearsTheWay = action
        return context
    }

    private static func leadsToTabs(_ piece: BarPiece) -> Bool { piece == .tabs || piece == .spaces }

    /// Whether `piece` is on screen, wherever the bar has it.
    private func shows(_ piece: BarPiece) -> Bool {
        rowPieces.contains(piece) || fitted.lead == piece || fitted.trail == piece
            || (showsColumn && fitted.column.contains(piece))
    }

    /// Clears the way and then runs `action`.
    func run(_ action: () -> Void) {
        clearsTheWay()
        action()
    }
}
