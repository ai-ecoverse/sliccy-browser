import SwiftUI

extension MobileBrowserRootContent {
    func selectTab(_ id: UUID) {
        openingKeyboard?.personTakesOver()
        dismissAddressFocus()
        closeSideTabs()
        let dismissesFloatingPhoneSidebar =
            presentation.dismissesSidebarOnTabSelection(
                sidebarPresentation: navigation.regularSidebarPresentation
            )
        model.selectTab(id)
        if dismissesFloatingPhoneSidebar {
            hideRegularSidebar()
        }
    }

    /// Reopens a tab the shown Space closed and shows its page, as the
    /// Archive does.
    func reopenClosedTab(_ tabID: UUID, in space: BrowserSpaceRuntimeAssignment) {
        BrowserSidebarUtilityCoordinator(
            browser: browser, pages: pages, spaceAccess: spaceAccess, selectTab: selectTab, openURL: openURL
        )
        .actions.restoreArchivedTab(tabID, space)
    }

    func submitAddress() {
        guard model.submitAddress() else { return }
        isAddressEditing = false
    }

    func openURL(_ url: URL) {
        closeSideTabs()
        model.openURL(url)
    }

    /// Opens a new tab's palette, which takes the keyboard. A palette that
    /// appears holds what the person types from now on until its field takes
    /// the keyboard.
    func beginNewTab() {
        openingKeyboard?.personTakesOver()
        openNewTabPalette()
    }

    /// Opens the new tab a launch starts on, which takes the keyboard as a
    /// new tab does, unless a link from another app opened Crest.
    func openLaunchNewTab() {
        openingKeyboard?.launchOpensNewTab()
        openNewTabPalette()
    }

    private func openNewTabPalette() {
        closeSideTabs()
        if commandPaletteMode != .newTab, let windowAnchor { BrowserCommandPaletteTypeahead.hold(in: windowAnchor) }
        presentation.beginNewTab(in: self)
    }

    func openLocation() {
        openingKeyboard?.personTakesOver()
        closeSideTabs()
        presentation.openLocation(in: self)
    }

    func focusStartPageCommandPalette() {
        model.focusStartPageAddress()
        isAddressEditing = false
        addressFocusRequest &+= 1
    }

    func showTabViewer() {
        dismissAddressFocus()
        model.showTabViewer()
    }

    /// Opens the tabs beside the page of a phone on its side, or closes them.
    func toggleSideTabs() {
        dismissAddressFocus()
        dismissCommandPalette()
        navigation.sideTabsAreOpen.toggle()
    }

    /// Closes the tabs open beside the page of a phone on its side.
    func closeSideTabs() {
        guard navigation.sideTabsAreOpen else { return }
        navigation.sideTabsAreOpen = false
    }

    /// Whether a page is on show with its bar in a column beside it.
    private var pageHasSideColumn: Bool {
        presentation.presentsPageOverTabViewer && navigation.compactShowsPage && barStandsBesidePage
    }

    func finishCompactTransition(_ predictedEndTranslation: CGSize) {
        guard presentation.presentsPageOverTabViewer else { return }
        guard compactTransition.commits(predictedEndTranslation: predictedEndTranslation) else { return }
        isAddressEditing = false
        compactTransition.finish(in: self)
    }

    /// Brings the sidebar up from the compact chrome's upward swipe, in the
    /// placement this window already keeps it in.
    ///
    /// `MobileCompactSidebarRevealDestination` carries the reasoning. The short of it
    /// is that the full-screen viewer is the docked sidebar, so a docked window
    /// goes on landing there, while an undocked one — which only has this
    /// toolbar to swipe because a split is on show — floats the sidebar over the
    /// split instead of dropping the split to reach it.
    func revealSidebarFromCompactChrome() {
        MobileCompactSidebarRevealDestination.destination(
            sidebarPresentation: navigation.regularSidebarPresentation
        )
        .reveal(in: self)
    }

    /// Shows the tab the address bar's swipe landed on, which the core chose
    /// from the shown Space. Keyboard Space switching (⌥⌘←/→) goes through
    /// the core's commands, not through here, and the swipe never switches
    /// Spaces.
    func showSwipedTab(_ tabID: UUID) {
        model.showSwipedTab(tabID)
    }

    /// Shows or hides the sidebar, where the window keeps one.
    func toggleSidebar() {
        guard !pageHasSideColumn else { return toggleSideTabs() }
        // A layout with no sidebar has none to hide, now or once it has one.
        if !presentation.presentsPageOverTabViewer, let layout = model.windowLayout.current, layout.sidebar == nil {
            return
        }
        if presentation.presentsPageOverTabViewer, navigation.compactShowsPage {
            dismissAddressFocus()
        }
        model.toggleSidebar(
            presentation: presentation,
            reduceMotion: reduceMotion
        )
    }

    func hideRegularSidebar() {
        model.hideRegularSidebar(reduceMotion: reduceMotion)
    }

    func showRegularSidebar() {
        model.showRegularSidebar(reduceMotion: reduceMotion)
    }

    /// Floats the sidebar over the page for a command that works in it, unless
    /// it is docked beside the page already, where it stays.
    func showHiddenRegularSidebar() {
        guard !navigation.regularSidebarStandsDocked else { return }
        showRegularSidebar()
    }

    func toggleRegularSidebar() {
        model.toggleSidebar(
            presentation: .regular,
            reduceMotion: reduceMotion
        )
    }

    func commitRegularSidebarWidth(_ width: CGFloat) {
        guard let committedWidth = model.commitSidebarWidth(width) else { return }
        storedRegularSidebarWidth = Double(committedWidth)
    }

    func toggleCompactSidebar() {
        dismissAddressFocus()
        model.toggleSidebar(
            presentation: .compact,
            reduceMotion: reduceMotion
        )
    }

    /// Gets the window ready to show the Space it went to, whose Start Page
    /// leaves the keyboard down.
    func prepareForSpaceSwitch() {
        dismissAddressFocus()
        if showsStartPage { openingKeyboard?.spaceOpensOnStartPage() }
    }

    func dismissAddressFocus() {
        isAddressEditing = false
        BrowserAddressFocusDismissal.dismiss()
    }
}
