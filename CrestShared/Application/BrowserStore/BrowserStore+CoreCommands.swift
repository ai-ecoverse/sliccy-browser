import Foundation

// Store commands use the owned core session: they send intent and name this
// window, which the core's device moves when the command commits.
extension BrowserStore {
    /// The name a new folder takes, in the app's language.
    static var newFolderTitle: String { String(localized: "New Folder") }

    /// The name a new group takes, in the app's language.
    static var newGroupTitle: String { String(localized: "New Group") }

    /// Files the Space's loose open tabs into a Group for each of Tidy's
    /// `topics`, in one edit. Throws the rule that refused it, such as a tab
    /// that moved while the topics were found.
    func tidySessionTabs(into topics: [TidyTopic], in spaceID: UUID) throws(Rejection) {
        _ = try family.commit(TidyTabs(workspaceID: family.workspaceID, spaceID: spaceID, topics: topics), from: self)
    }

    /// Keeps a Quick Window's or Peek's page as a new tab of `spaceID` at the
    /// address the page shows, which this window then shows when `shows`, and
    /// answers the core's promotion: the tab's identity and whether the tab
    /// may take the live page. Nil when a rule refused it, such as a locked
    /// Space or a page already kept.
    func promoteTransientPage(_ page: CorePage, into spaceID: UUID, shows: Bool) -> TransientPagePromoted? {
        let promotion = PromoteTransientPage(
            workspaceID: family.workspaceID, windowID: windowID, pageID: page.id, spaceID: spaceID,
            placement: .current, shows: shows)
        return family.perform(promotion, from: self)?.changes.compactMap(\.transientPagePromoted).first {
            $0.pageID == page.id
        }
    }

    /// Opens a tab showing `content` in `placement`'s section and answers its
    /// identity, or nil when the core refused it. `opening` says why it opens,
    /// by which the core places it: after `origin` and outside its split, or
    /// where the app's preferences put links or new tabs. The core resolves
    /// its address and names a page it was given no title for.
    @discardableResult
    func openSessionTab(
        _ content: TabContent, in spaceID: UUID, placement: TabPlacement = .current,
        insertingAfter origin: UUID? = nil, shouldSelect: Bool = true, opening: TabOpening = .beside
    ) -> UUID? {
        let id = UUID()
        let tab = OpenTab(
            workspaceID: family.workspaceID, windowID: windowID, spaceID: spaceID, tabID: id,
            content: content, placement: placement, afterTabID: origin, shows: shouldSelect,
            opening: opening)
        return family.perform(tab, from: self) == nil ? nil : id
    }

    /// Whether closing `id` leaves only its window to close: the core keeps
    /// the Start Page that is its Space's only tab.
    func closingLeavesOnlyTheWindow(_ id: UUID, in spaceID: UUID) -> Bool {
        let closing = CloseTab(
            workspaceID: family.workspaceID, windowID: windowID, spaceID: spaceID, tabID: id, returnTabID: nil)
        return family.refusal(of: closing, from: self)?.lastStartPage != nil
    }

    /// Takes back what `offer` names: the core opens the tabs it archived again
    /// where they stood, and this window shows its Space on the tab it showed
    /// then. A saved folder's tabs come back under new identities, on the pages
    /// the archived ones kept. Answers whether every tab came back as itself,
    /// which is what archiving them again names. Throws the rule that refused
    /// it, such as `ClearedTabsGone` once nothing is left to bring back.
    @discardableResult
    func restoreClearedTabs(_ offer: OfferClearUndo) throws(Rejection) -> Bool {
        let archived = spaceModel(offer.spaceID).map(BrowserTabCopySources.init(archivedIn:))
        let copies = try family.commit(
            RestoreClearedTabs(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: offer.spaceID, clearID: offer.clearID),
            from: self
        ).compactMap(\.tabCopied).filter { $0.workspaceID == family.workspaceID }
        if let archived { prepareAcceptedCopies(copies, from: archived) }
        return copies.isEmpty
    }
}
