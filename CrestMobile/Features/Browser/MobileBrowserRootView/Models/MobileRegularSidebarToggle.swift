/// A regular-width window's sidebar toggle: a hidden or floating sidebar docks
/// beside the page, and a docked one hides. While a fold divides a split's
/// pages there is no room beside them, so a hidden sidebar floats over them
/// and a floating one hides. Where a fold gives the open tabs a half as cards,
/// the toggle puts those away and brings them back, and the sidebar the person
/// chose stays as it is.
struct MobileRegularSidebarToggle: BrowserSidebarToggleHandler {
    // MARK: - Variables

    let navigation: MobileBrowserNavigationState

    // MARK: - Actions - Toggle

    func toggleCollapsedSidebar() {
        guard navigation.cardsHalf == nil else {
            navigation.bringCardsBack()
            return
        }
        guard !navigation.foldDividesSplit else {
            navigation.showRegularSidebar()
            return
        }
        navigation.dockRegularSidebar()
    }

    func toggleFloatingSidebar() {
        guard !navigation.foldDividesSplit else {
            navigation.hideRegularSidebar()
            return
        }
        navigation.dockRegularSidebar()
    }

    func toggleDockedSidebar() {
        guard navigation.cardsHalf == nil else {
            navigation.putCardsAway()
            return
        }
        navigation.hideRegularSidebar()
    }
}
