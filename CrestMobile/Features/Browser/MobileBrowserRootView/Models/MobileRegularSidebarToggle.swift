/// A regular-width window's sidebar toggle: a hidden sidebar comes back where
/// the device reveals one, a floating one docks beside the page, and a docked
/// one hides.
struct MobileRegularSidebarToggle: BrowserSidebarToggleHandler {
    // MARK: - Variables

    let navigation: MobileBrowserNavigationState

    // MARK: - Actions - Toggle

    func toggleCollapsedSidebar() {
        navigation.showRegularSidebar()
    }

    func toggleFloatingSidebar() {
        navigation.dockRegularSidebar()
    }

    func toggleDockedSidebar() {
        navigation.hideRegularSidebar()
    }
}
