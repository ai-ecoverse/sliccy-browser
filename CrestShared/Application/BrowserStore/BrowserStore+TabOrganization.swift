import Foundation

// MARK: - Organization

extension BrowserStore {
    /// Pins a tab of the Space this window shows, or returns a pinned one to
    /// the open tabs, as the core places each. Answers whether it moved, and
    /// throws the rule that refused it, such as full pinned tabs, which shake.
    @discardableResult
    func togglePin(_ id: UUID) throws(Rejection) -> Bool {
        guard let space = shownSpace else { return false }
        do throws(Rejection) {
            try family.commit(
                TogglePin(workspaceID: family.workspaceID, spaceID: space.id, tabID: id, windowID: windowID),
                from: self)
        } catch {
            shakePins(refusing: error, in: space)
            throw error
        }
        return true
    }

    /// Shakes the pins of `space`, or of the Space the window shows, where
    /// `refusal` says they have no room for one more, as a full piece does.
    func shakePins(refusing refusal: Rejection?, in space: SpaceModel? = nil) {
        guard refusal?.pinnedTabsFull != nil, let space = space ?? shownSpace else { return }
        tabMultiSelection.shake(pins: space.shownPins.map(\.id))
    }

    @discardableResult
    func moveTab(
        _ id: UUID,
        from sourceSpaceID: UUID? = nil,
        to placement: TabPlacement,
        folderID: UUID? = nil,
        before destinationTabID: UUID? = nil
    ) -> Bool {
        guard let actualSourceSpace = spaceModels.first(where: { $0.tabs.model(id) != nil }),
            !isDeleting(actualSourceSpace.id), !isDeleting(selectedSpaceID),
            sourceSpaceID == nil || sourceSpaceID == actualSourceSpace.id,
            let destinationSpace = shownSpace
        else {
            return false
        }
        return commitTabMove(
            id,
            from: BrowserSpaceRuntimeAssignment(space: actualSourceSpace),
            into: BrowserSpaceRuntimeAssignment(space: destinationSpace),
            to: placement,
            folderID: folderID,
            before: destinationTabID
        )
    }

    @discardableResult
    func moveTab(
        _ id: UUID,
        from sourceSpaceID: UUID,
        into destinationSpaceID: UUID
    ) -> Bool {
        guard !isDeleting(sourceSpaceID), !isDeleting(destinationSpaceID),
            let sourceSpace = spaceModel(sourceSpaceID), sourceSpace.shownTab(id) != nil,
            let destinationSpace = spaceModel(destinationSpaceID)
        else { return false }
        return commitTabMove(
            id,
            from: BrowserSpaceRuntimeAssignment(space: sourceSpace),
            into: BrowserSpaceRuntimeAssignment(space: destinationSpace),
            to: nil,
            folderID: nil,
            before: nil
        )
    }

    private func commitTabMove(
        _ id: UUID,
        from source: BrowserSpaceRuntimeAssignment,
        into destination: BrowserSpaceRuntimeAssignment,
        to placement: TabPlacement?,
        folderID: UUID?,
        before destinationTabID: UUID?
    ) -> Bool {
        if source == destination, let placement {
            // The core takes a tab out of its split for a section that keeps none.
            return moveSessionTab(id, in: source.spaceID, to: placement, folderID: folderID, before: destinationTabID)
        }
        return moveTabBetweenSpaces(
            id,
            from: source.spaceID,
            into: destination.spaceID,
            to: placement,
            folderID: folderID,
            before: destinationTabID
        )
    }

    private func moveTabBetweenSpaces(
        _ id: UUID,
        from sourceSpaceID: UUID,
        into destinationSpaceID: UUID,
        to placement: TabPlacement? = nil,
        folderID: UUID? = nil,
        before destinationTabID: UUID? = nil
    ) -> Bool {
        guard spaceModel(sourceSpaceID) != nil, spaceModel(destinationSpaceID) != nil else { return false }
        return family.perform(
            MoveTabToSpace(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: sourceSpaceID,
                tabID: id, destinationSpaceID: destinationSpaceID, placement: placement,
                folderID: folderID, beforeTabID: destinationTabID),
            from: self) != nil
    }

    /// Copies a tab among the open tabs, under an identity the core gives it,
    /// and shows the copy, unless the window shows the Space manager. Answers
    /// the copy, or nil when the core refused it.
    @discardableResult
    func duplicateTab(
        _ id: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> UUID? {
        guard spaceModel(matching: assignment)?.shownTab(id) != nil else { return nil }
        return sendCopying(
            DuplicateTab(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: assignment.spaceID, tabID: id,
                placement: nil, shows: true),
            in: assignment.spaceID)?.first?.copyTabID
    }

    @discardableResult
    func duplicateSelectedTab() -> UUID? {
        guard let space = shownSpace, let tab = shownTab else { return nil }
        return duplicateTab(tab.id, matching: BrowserSpaceRuntimeAssignment(space: space))
    }

}

// MARK: - Split Groups

extension BrowserStore {
    /// Joins a dragged tab to the split group `targetTabID` belongs to.
    ///
    /// The destination is the item's own Space: a split never spans Spaces, so
    /// a drag that started in another Space is refused outright rather than
    /// quietly relocating the tab first.
    @discardableResult
    func addTabToSplit(
        _ item: BrowserTabDragItem,
        joining targetTabID: UUID,
        at memberIndex: Int?
    ) -> Bool {
        guard presentsSpace(item.spaceID), let space = spaceModel(matching: item.spaceAssignment) else {
            return false
        }
        return sendCopying(
            JoinSplit(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: space.id,
                tabID: item.tabID, targetTabID: targetTabID, index: memberIndex),
            in: space.id) != nil
    }

    /// Removal relocates the departing tab past its run, so it goes through the
    /// same presented-Space requirement every other placement move has.
    @discardableResult
    func removeTabFromSplit(
        _ tabID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil, presentsSpace(assignment.spaceID) else { return false }
        return family.send(
            LeaveSplit(workspaceID: family.workspaceID, spaceID: assignment.spaceID, tabID: tabID), from: self)
    }

    /// Drops a card into an explicit slot of its own split run.
    ///
    /// The index is the one the domain clamps, so a drag may hand over whatever
    /// gap the pointer is nearest without checking the ends first.
    @discardableResult
    func moveSplitMember(
        _ tabID: UUID,
        toMemberIndex memberIndex: Int,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil, presentsSpace(assignment.spaceID) else { return false }
        return family.send(
            MoveSplitMember(
                workspaceID: family.workspaceID, spaceID: assignment.spaceID, tabID: tabID,
                index: memberIndex, expectedGroupID: nil, expectedMembers: nil),
            from: self)
    }

    /// Steps a card one or more slots along its run. Selection is untouched:
    /// the card the person is moving is the card they keep looking at.
    @discardableResult
    func moveSplitMember(
        _ tabID: UUID,
        by offset: Int,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil, presentsSpace(assignment.spaceID) else { return false }
        return family.send(stepping(tabID, by: offset, in: assignment.spaceID), from: self)
    }

    /// Whether stepping `tabID` `offset` slots would move anything, as the
    /// core answers it, in a Space this window presents.
    ///
    /// One predicate for every surface that offers the move: the menu-bar items,
    /// the iPad chords, and both context menus dim themselves with this.
    func canMoveSplitMember(
        _ tabID: UUID,
        by offset: Int,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard presentsSpace(assignment.spaceID), spaceModel(matching: assignment) != nil else { return false }
        return family.canSend(stepping(tabID, by: offset, in: assignment.spaceID), from: self)
    }

    private func stepping(_ tabID: UUID, by offset: Int, in spaceID: UUID) -> StepSplitMember {
        StepSplitMember(workspaceID: family.workspaceID, spaceID: spaceID, tabID: tabID, offset: offset)
    }

    @discardableResult
    func dissolveSplit(
        containing tabID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard let space = spaceModel(matching: assignment), let groupID = space.shownTab(tabID)?.splitGroupID else {
            return false
        }
        return family.send(
            DissolveSplit(workspaceID: family.workspaceID, spaceID: space.id, groupID: groupID),
            from: self)
    }

    @discardableResult
    func setSplitGroupTitle(
        _ title: String?,
        groupID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        return family.send(
            NameSplit(
                workspaceID: family.workspaceID, spaceID: assignment.spaceID, groupID: groupID,
                name: title),
            from: self)
    }

    @discardableResult
    func setSplitGroupEmojiIcon(
        _ emoji: String?,
        groupID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        return family.send(
            SetSplitIcon(workspaceID: family.workspaceID, spaceID: assignment.spaceID, groupID: groupID, emoji: emoji),
            from: self)
    }

    @discardableResult
    func setSplitGroupTint(
        _ tint: BrandColor?,
        groupID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        return family.send(
            TintSplit(
                workspaceID: family.workspaceID, spaceID: assignment.spaceID, groupID: groupID,
                tint: tint),
            from: self)
    }

    /// Shows the split `groupID` as one row of its tabs side by side, or opens
    /// it out, its tabs listed under its header, whatever Compact Splits says.
    @discardableResult
    func setSplitGroupCompact(
        _ isCompact: Bool,
        groupID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        return family.send(
            CompactSplit(
                workspaceID: family.workspaceID, spaceID: assignment.spaceID, groupID: groupID, isCompact: isCompact),
            from: self)
    }

    /// Collapses the split `groupID` to its tabs' icons where a bar shows it,
    /// or shows its tabs whole again.
    @discardableResult
    func setSplitGroupCollapsedToIcons(
        _ isCollapsed: Bool,
        groupID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard spaceModel(matching: assignment) != nil else { return false }
        return family.send(
            CollapseSplitToIcons(
                workspaceID: family.workspaceID, spaceID: assignment.spaceID, groupID: groupID,
                isCollapsed: isCollapsed),
            from: self)
    }

    /// The tab "Split With Next Tab" would add to the split of the tab this
    /// window shows, as the core answers it: the next tab row in the shown
    /// tab's own sidebar list that is in no split, when the core would join it.
    var nextSplitJoinCandidate: UUID? {
        (try? core.query(SplitJoinCandidate(windowID: windowID)))?.tabID
    }

    /// The tabs a swipe reaches back and on from the tab this window shows, as
    /// the core answers it: card by card through a split, then the nearest card
    /// of the next stop of its sidebar, and nothing past either end, so a swipe
    /// never leaves the Space.
    var swipeNeighbors: SwipeNeighborTabs {
        (try? core.query(SwipeNeighbors(windowID: windowID))) ?? SwipeNeighborTabs(previousTabID: nil, nextTabID: nil)
    }

    /// "Open Link in Split View": the link opens as a new tab beside the tab it
    /// came from, and the two present as one split.
    ///
    /// The core commits the new tab and any durable destination copies together
    /// after validating the complete join.
    @discardableResult
    func openLinkInSplit(
        url: URL,
        joining targetTabID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> UUID? {
        guard canOpenLinkInSplit(joining: targetTabID, matching: assignment) else { return nil }
        let openedID = UUID()
        guard
            sendCopying(
                OpenLinkInSplit(
                    workspaceID: family.workspaceID, windowID: windowID, spaceID: assignment.spaceID,
                    tabID: openedID, targetTabID: targetTabID, address: url.absoluteString),
                in: assignment.spaceID) != nil
        else { return nil }
        return openedID
    }

    /// Whether "Open Link in Split View" applies to the card presenting
    /// `tabID`.
    ///
    /// The web-content context menu asks this while AppKit holds the main
    /// thread, so it prepares the core command and releases it without
    /// starting anything: a Start Page is a draft the sidebar does not even
    /// list, and a full group takes no more cards. A refusal omits the item
    /// rather than dimming it — a menu that is rarely relevant reads better
    /// without a permanently disabled row.
    func canOpenLinkInSplit(
        joining tabID: UUID,
        matching assignment: BrowserSpaceRuntimeAssignment
    ) -> Bool {
        guard let space = spaceModel(matching: assignment), space.id == selectedSpaceID, space.shownTab(tabID) != nil
        else { return false }
        return family.canSend(
            OpenLinkInSplit(
                workspaceID: family.workspaceID, windowID: windowID, spaceID: space.id, tabID: UUID(),
                targetTabID: tabID, address: OpenLinkInSplit.probeAddress),
            from: self)
    }

    /// Split-level link operations for a page pool. The macOS web-content
    /// context menu asks `canOpenLink` while it is building itself and calls
    /// `openLink` when the person picks the item.
    var splitLinkHost: BrowserSplitLinkHost {
        BrowserSplitLinkHost(
            canOpenLink: { [weak self] tabID, assignment in
                self?.canOpenLinkInSplit(joining: tabID, matching: assignment)
                    ?? false
            },
            openLink: { [weak self] url, tabID, assignment in
                self?.openLinkInSplit(
                    url: url,
                    joining: tabID,
                    matching: assignment
                )
            }
        )
    }
}

// MARK: - Selection

extension BrowserStore {
    /// Shows another Space in this window. What a window shows is the core
    /// device's, and never part of the session.
    func selectSpace(_ id: UUID) {
        guard id != selectedSpaceID, !isDeleting(id), spaceModel(id) != nil else { return }
        selectPresentedSpace(id)
    }

    func selectTab(_ id: UUID) {
        guard let space = shownSpace, activateSessionTab(id, in: space.id) else { return }
    }

    /// Stops showing a tab without closing it: the window returns to the tab
    /// it showed before in the shown Space, or shows nothing there.
    func selectDismissalFallback(afterDismissing id: UUID) {
        guard let space = shownSpace else { return }
        dismissShownTab(id, in: space.id)
    }
}
