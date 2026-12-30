import SwiftUI

extension MobileBrowserRootContent {
    /// Whether the regular shell shows its overlay palette: one was asked for,
    /// over a selected tab the palette can act on.
    var isCommandPaletteShown: Bool {
        guard commandPaletteMode != nil, !presentation.presentsPageOverTabViewer,
            let source = browser.shownTabAssignment
        else {
            return false
        }
        return model.isPaletteSourceAvailable(source)
    }

    /// Whether a wide window shows its address field, in a bar or in a
    /// presented sidebar that holds it.
    private var isAddressOnScreen: Bool {
        guard let placement = model.windowLayout.current else { return navigation.regularSidebarIsPresented }
        return placement.showsAddress || navigation.regularSidebarIsPresented && placement.sidebarHoldsAddress
    }

    /// Which side of the field-to-palette morph holds the shared identity.
    /// Only the regular sidebar sits beside the overlay palette.
    var commandPaletteHandoff: BrowserCommandPaletteHandoff {
        .resolve(
            isPaletteShown: isCommandPaletteShown,
            isFieldOnScreen: isAddressOnScreen,
            animates: BrowserCommandSurfaceMorph.animatesCommandPalette(reduceMotion: reduceMotion)
        )
    }

    /// Opens the Library on `surface`, or puts away the list the window shows
    /// when it is that one. The Library itself goes whichever list it is on.
    func toggleList(_ surface: BrowserUtilitySurface) {
        guard let shown = shownList, shown == surface || surface == .library else {
            return presentation.presentList(surface, in: self)
        }
        if presentedListSheet != nil { presentedListSheet = nil } else { navigation.utilityPresentation.dismiss() }
    }

    func dismissCommandPalette() {
        commandPaletteMode = nil
    }

    // MARK: - Actions - Following a command

    /// What the window shows, which says what a command moved.
    struct ShownPlace {
        let spaceID: UUID
        let tabID: UUID?
        /// The cards on screen beside the shown tab.
        let cardIDs: [UUID]
        /// Every tab the shown Space holds.
        let heldTabIDs: Set<UUID>
    }

    var shownPlace: ShownPlace {
        ShownPlace(
            spaceID: browser.selectedSpaceID, tabID: browser.shownTab?.id, cardIDs: browser.shownCards.map(\.id),
            heldTabIDs: Set(browser.shownSpace?.tabs.models.map(\.id) ?? []))
    }

    /// Shows what `command` left the window on, which showed `shown` before
    /// it. One that picks a tab or a Space brings its page forward even where
    /// the window showed it already, as from the tab viewer. One that moved
    /// neither leaves the window as it is, and so does one that put tabs away
    /// from the tab viewer: nobody picked the tab that is shown for them.
    func follow(_ command: BrowserCommand, from shown: ShownPlace) {
        let now = shownPlace
        if navigation.defersPageActivation, now.spaceID == shown.spaceID,
            !shown.heldTabIDs.isSubset(of: now.heldTabIDs)
        {
            return
        }
        if now.spaceID != shown.spaceID || command.selects == .space {
            model.synchronizePages()
            prepareForSpaceSwitch()
            model.showSelectedSpace()
        } else if now.tabID != shown.tabID, let tabID = now.tabID, shown.cardIDs.contains(tabID),
            now.cardIDs == shown.cardIDs
        {
            // The cards already on screen stay as they are, so the window
            // presents nothing again.
            model.synchronizePages()
            dismissAddressFocus()
            model.synchronizeAddress()
        } else if now.tabID != shown.tabID || command.selects != nil {
            model.synchronizePages()
            dismissAddressFocus()
            model.showSelectedTab()
        }
    }
}
