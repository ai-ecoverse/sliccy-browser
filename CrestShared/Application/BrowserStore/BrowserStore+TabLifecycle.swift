import Foundation

// MARK: - Opening

extension BrowserStore {
    /// Opens the new tab the person asked for: a Start Page where the app's
    /// preferences put a new tab.
    @discardableResult
    func openNewTab() -> UUID? {
        showStartPage(outsideSplits: false, placesAsNewTab: true)
    }

    /// Presents the Start Page before the person chooses a restored tab.
    ///
    /// Launch presentation is intentionally runtime-only. The durable session
    /// keeps its restored selection, so merely opening and closing Crest does
    /// not turn the Start Page draft into the next "last active tab."
    @discardableResult
    func presentStartPageForLaunch() -> UUID? {
        showStartPage(outsideSplits: false)
    }

    /// Like launch presentation, entering an unloaded Space keeps the
    /// remembered tab intact and does not persist a replacement selection.
    @discardableResult
    func presentStartPageForSpaceEntry() -> UUID? {
        showStartPage(outsideSplits: true)
    }

    /// Shows a Start Page in the Space this window shows, which the core
    /// chooses or opens, and answers it. With `placesAsNewTab` it goes where
    /// the app's preferences put a new tab, which may be the folder the shown
    /// tab sits in, whether it is new or was left open unused.
    private func showStartPage(outsideSplits: Bool, placesAsNewTab: Bool = false) -> UUID? {
        guard let space = shownSpace else { return nil }
        let opening = ShowStartPage(
            workspaceID: family.workspaceID, windowID: windowID, spaceID: space.id, tabID: UUID(),
            outsideSplits: outsideSplits, placesAsNewTab: placesAsNewTab)
        guard family.perform(opening, from: self) != nil else { return nil }
        return selectedTabID(in: space.id)
    }

    @discardableResult
    func openNewTab(url: URL) -> UUID? {
        guard let space = shownSpace else { return nil }
        return openSessionTab(.page(url), in: space.id, insertingAfter: selectedTabID(in: space.id))
    }

    @discardableResult
    func openNewTab(url: URL, in spaceID: UUID) -> UUID? {
        openNewTab(url: url, in: spaceID, selecting: true)
    }

    /// Opens `url` in a new tab after the one shown in Space `spaceID`, or
    /// where the app's preferences put a tab that opens for `opening`, which
    /// may be in the folder the shown tab sits in.
    @discardableResult
    func openNewTab(
        url: URL,
        in spaceID: UUID,
        selecting: Bool,
        opening: TabOpening = .beside
    ) -> UUID? {
        guard !isDeleting(spaceID), spaceModel(spaceID) != nil else { return nil }
        return openSessionTab(
            .page(url), in: spaceID, insertingAfter: selectedTabID(in: spaceID), shouldSelect: selecting,
            opening: opening)
    }

    @discardableResult
    func openNewTab(
        url: URL,
        matching assignment: BrowserSpaceRuntimeAssignment,
        selecting: Bool = true
    ) -> UUID? {
        guard spaceModel(matching: assignment) != nil else { return nil }
        return openNewTab(
            url: url,
            in: assignment.spaceID,
            selecting: selecting
        )
    }

    /// Opens `url` in a new tab of Space `spaceID`, where links open, for a
    /// link that comes from no tab: one another app handed Crest, a visit from
    /// History, or a page Crest itself points to, such as a release's notes.
    /// The tab shown there may say where it goes, but never which folder it
    /// joins.
    @discardableResult
    func openLink(_ url: URL, in spaceID: UUID) -> UUID? {
        guard !isDeleting(spaceID), spaceModel(spaceID) != nil else { return nil }
        return openSessionTab(.page(url), in: spaceID, opening: .link)
    }

    @discardableResult
    func openLink(_ url: URL, matching assignment: BrowserSpaceRuntimeAssignment) -> UUID? {
        guard spaceModel(matching: assignment) != nil else { return nil }
        return openLink(url, in: assignment.spaceID)
    }

    /// Opens `url` in a new tab behind the one shown in Space `spaceID`, as a
    /// person asked from a link, and confirms it. Tabs opened for anyone else,
    /// such as an agent, use `openNewTab`.
    @discardableResult
    func openBackgroundTab(url: URL, in spaceID: UUID) -> UUID? {
        guard let tabID = openNewTab(url: url, in: spaceID, selecting: false, opening: .link) else { return nil }
        interactionObserver?.browserDidOpenBackgroundTab()
        return tabID
    }

    /// Opens `url` in a new tab of Space `spaceID` for a modified link,
    /// selected when `selecting`, and answers the tab with its Space.
    func openModifiedLink(_ url: URL, in spaceID: UUID, selecting: Bool) -> BrowserModifiedLinkRegistration? {
        let opened =
            selecting
            ? openNewTab(url: url, in: spaceID, selecting: true, opening: .link)
            : openBackgroundTab(url: url, in: spaceID)
        guard let tabID = opened,
            let space = spaceModel(spaceID),
            let tab = space.shownTab(tabID)
        else { return nil }
        return BrowserModifiedLinkRegistration(tab: tab, space: space)
    }

    /// Closes a tab the way its section closes one: the core archives an open
    /// tab and puts a saved or pinned tab's page away. A window that showed it
    /// returns to the tab it showed before, which the core's device chooses.
    /// False when a rule refused it. Where the core asks the tab's page first,
    /// the tab closes once it answered, after this returns.
    @discardableResult
    func closeTab(_ id: UUID, in spaceID: UUID) -> Bool {
        family.perform(
            CloseTab(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: spaceID, tabID: id, returnTabID: nil),
            from: self) != nil
    }

    /// Puts the pages of several saved or pinned tabs of one Space away
    /// together, so their pages are asked once and a window that showed one of
    /// them returns to a tab outside them.
    func putAwayTabs(_ tabIDs: [UUID], matching assignment: BrowserSpaceRuntimeAssignment) {
        guard spaceModel(matching: assignment) != nil else { return }
        family.send(
            PutAwayTabs(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: assignment.spaceID, tabIDs: tabIDs),
            from: self)
    }

    /// Opens an address from outside this window's pages in the Space it shows,
    /// as `openAddress` does. A link another app sends goes to the Space the
    /// core picks for it instead, with `openLink`.
    @discardableResult
    func openExternalURL(_ url: URL) -> Bool {
        guard ExternalWebLink.accepts(url), let space = shownSpace else { return false }
        return openAddress(url, in: space.id)
    }

    /// Opens `url` in a Space this window shows: the Start Page on show there
    /// takes it, or a new tab opens it, which the core decides. With
    /// `placesAsNewTab`, as for a new tab the person typed in the palette, that
    /// tab goes where the app's preferences put a new tab.
    @discardableResult
    func openAddress(_ url: URL, in spaceID: UUID, placesAsNewTab: Bool = false) -> Bool {
        let opening = OpenAddress(
            workspaceID: family.workspaceID, windowID: windowID, spaceID: spaceID, tabID: UUID(),
            address: url.absoluteString, placesAsNewTab: placesAsNewTab)
        return family.perform(opening, from: self) != nil
    }
}

// MARK: - Metadata

extension BrowserStore {
    @discardableResult
    func closeTab(
        _ id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment)?.shownTab(id) != nil else { return false }
        return closeTab(id, in: assignment.spaceID)
    }

    /// Archives the Space's open tabs, but for the tab this window shows there
    /// when `keepingShownTab`. The core remembers the clear, which it has the
    /// window offer to take back. False when a rule refused it.
    @discardableResult
    func clearCurrentTabs(
        matching assignment: BrowserSpaceRuntimeAssignment,
        keepingShownTab: Bool
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        let clear = ClearCurrentTabs(
            workspaceID: family.workspaceID, windowID: windowID, spaceID: assignment.spaceID, clearID: UUID(),
            keptTabID: keepingShownTab ? selectedTabID(in: assignment.spaceID) : nil)
        return family.perform(clear, from: self) != nil
    }

    @discardableResult
    func deleteTab(
        _ id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        return family.perform(
            DeleteTab(workspaceID: family.workspaceID, windowID: windowID, spaceID: assignment.spaceID, tabID: id),
            from: self) != nil
    }

    @discardableResult
    func setTabCustomTitle(
        _ title: String?,
        for id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment)?.shownTab(id) != nil else { return false }
        return family.send(
            RenameTab(workspaceID: family.workspaceID, spaceID: assignment.spaceID, tabID: id, title: title),
            from: self)
    }

    /// Makes `address`, as the person typed it, the saved address of the
    /// tab, and answers what to tell the person when the core refuses it, as it
    /// does text that names no address.
    func setSavedAddress(
        _ address: String, for id: UUID, matching assignment: BrowserSpaceRuntimeAssignment
    ) -> String? {
        guard spaceModel(matching: assignment)?.shownTab(id) != nil else { return nil }
        do {
            try family.commit(
                EditSavedAddress(
                    workspaceID: family.workspaceID, spaceID: assignment.spaceID, tabID: id, address: address),
                from: self)
            return nil
        } catch {
            return error.unsupportedAddress == nil
                ? error.explanation : String(localized: "Enter a website address.")
        }
    }

    /// Gives the tab `emoji` as its icon, which the core refuses when its
    /// first character does not present as an emoji.
    @discardableResult
    func setTabEmojiIcon(
        _ emoji: String,
        for id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        chooseTabIcon(.emoji, emoji: emoji, for: id, matching: assignment)
    }

    @discardableResult
    func setTabFavicon(
        _ faviconData: Data,
        iconAccent: TabIconAccent?,
        for id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        chooseTabIcon(.pulled, faviconData: faviconData, iconAccent: iconAccent, for: id, matching: assignment)
    }

    @discardableResult
    func clearTabIcon(
        for id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        chooseTabIcon(.automatic, for: id, matching: assignment)
    }

    /// Chooses how a tab's icon is filled, and answers whether the core
    /// accepted the choice. A pulled icon wears `faviconData`, the image this
    /// platform holds for the page, so it needs one.
    private func chooseTabIcon(
        _ mode: TabIconMode, emoji: String? = nil, faviconData: Data? = nil,
        iconAccent: TabIconAccent? = nil, for id: UUID, matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment)?.shownTab(id) != nil,
            !mode.requiresFavicon || faviconData?.isEmpty == false
        else { return false }
        let choice = ChooseTabIcon(
            workspaceID: family.workspaceID, spaceID: assignment.spaceID, tabID: id, mode: mode, emoji: emoji,
            accent: iconAccent)
        return family.perform(choice, from: self, offering: faviconData) != nil
    }

    /// Returns a saved or pinned tab to the address it belongs to, and answers
    /// that address, including for a tab already there, or nil when the core
    /// refused it.
    @discardableResult
    func restoreTabSavedLocation(
        _ id: UUID,
        in spaceID: UUID
    ) -> URL? {
        let returning = ReturnToSavedAddress(workspaceID: family.workspaceID, spaceID: spaceID, tabID: id)
        guard family.perform(returning, from: self) != nil else { return nil }
        return spaceModel(spaceID)?.shownTab(id)?.address
    }

    /// Gives the selected tab, while it shows a native view or the Start
    /// Page, the address `input` names by its Space's rules, so a page can
    /// open for it. False when it changed nothing: the tab shows a web page,
    /// the input was blank, or a rule refused it.
    @discardableResult
    func navigateSelectedTab(to input: String) -> Bool {
        guard let space = shownSpace, let tab = shownTab, !tab.surface.showsPage else { return false }
        return family.send(
            NavigateTab(
                workspaceID: family.workspaceID, spaceID: space.id, tabID: tab.id, input: input),
            from: self)
    }
}
