import SwiftUI

/// The surface that shows a sidebar menu: the list it acts through, what it
/// edits in place, and how it asks before a folder goes. It asks the core for
/// the rows and hands a chosen one back.
@MainActor
struct BrowserSidebarMenuHost {
    // MARK: - Variables

    let context: BrowserSidebarListContext
    /// The Space the row was drawn for, as it stood then, so a menu can never
    /// act for a profile that replaced it.
    let assignment: BrowserSpaceRuntimeAssignment
    let direction: InterfaceLayoutDirection
    let allowsMultiSelection: Bool
    /// Whether the sidebar picks in a mode of its own, which the menu's Select
    /// starts, rather than with keys.
    let picksByTapping: Bool
    let sidebarInteraction: BrowserSidebarInteractionState?
    let editing: BrowserSidebarMenuEditing
    /// Asks before a folder goes with what it holds.
    let confirmDeletion: (() -> Void)?

    // MARK: - Initializers

    init(
        context: BrowserSidebarListContext, assignment: BrowserSpaceRuntimeAssignment, layoutDirection: LayoutDirection,
        allowsMultiSelection: Bool, picksByTapping: Bool = false,
        sidebarInteraction: BrowserSidebarInteractionState?, editing: BrowserSidebarMenuEditing,
        confirmDeletion: (() -> Void)?
    ) {
        self.context = context
        self.assignment = assignment
        direction = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        self.allowsMultiSelection = allowsMultiSelection
        self.picksByTapping = picksByTapping
        self.sidebarInteraction = sidebarInteraction
        self.editing = editing
        self.confirmDeletion = confirmDeletion
    }

    // MARK: - Actions - Reading

    /// What the core leaves out or dims because this surface can't do it.
    var surface: SidebarMenuSurface {
        SidebarMenuSurface(
            selectsItems: allowsMultiSelection, picksByTapping: picksByTapping, opensTabs: true,
            customizesLayout: true)
    }

    /// The menu of `subject`, or of the window's selection while it holds it.
    /// The core's answer is a value, so the menu observes the session, the
    /// window's room for pins and the pages it was made from.
    func rows(for subject: BrowserSidebarMenuSubject) -> [MenuRow] {
        let browser = context.browser
        _ = browser.sessionRevision
        _ = browser.windowModel?.pinnedRoom
        _ = context.pageAccess.residencyRevision()
        guard allowsMultiSelection, browser.selectedSpaceID == assignment.spaceID,
            let item = subject.item, let picks = BrowserSidebarSelection.picks(for: item, in: browser)
        else { return subject.rows(on: self) }
        let selection = SelectionContextMenu(
            workspaceID: browser.family.workspaceID, windowID: browser.windowID, spaceID: assignment.spaceID,
            tabIDs: picks.compactMap(\.tabID), folderIDs: picks.compactMap(\.folderID), surface: surface)
        return (try? browser.core.query(selection).rows) ?? []
    }

    /// The Space `choice` moves something to, whose crest its row draws.
    func destination(of choice: MenuChoice) -> BrowserSpaceIdentity? {
        choice.destinationSpaceID.flatMap { context.browser.spaceModel($0)?.identity }
    }

    // MARK: - Actions - Choosing

    /// Runs the row the person chose, while the window shows the Space the
    /// menu was drawn for, or its rows act as though it did, unlocked.
    func choose(_ choice: MenuChoice) {
        guard context.isCurrent(assignment) else { return }
        BrowserSidebarMenuTurn(host: self, choice: choice).run()
    }
}

extension MenuChoice {
    /// The Space the choice moves a tab, folder, selection, page or Space to, or opens a link in, or nil
    /// for a choice that names none.
    var destinationSpaceID: UUID? {
        switch self {
        case .folderToSpaceChoice(let choice): choice.destinationSpaceID
        case .joinSpaceGroupChoice(let choice): choice.primaryID
        case .pageLinkToSpaceChoice(let choice): choice.spaceID
        case .peekDestinationChoice(let choice): choice.spaceID
        case .selectionToSpaceChoice(let choice): choice.destinationSpaceID
        case .siteControlSpaceChoice(let choice): choice.spaceID
        case .tabToSpaceChoice(let choice): choice.destinationSpaceID
        default: nil
        }
    }
}
