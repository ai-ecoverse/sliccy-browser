/// The window of a phone on its side: where the bar's column stands beside its
/// page, and whether the buttons and the tabs are out there. Neither is saved,
/// and neither touches where the window keeps its sidebar.
@MainActor
struct MobileSideWindow {
    // MARK: - Variables

    let form: MobileSideForm
    let navigation: MobileBrowserNavigationState
    /// Whether the page needs the buttons whatever the person chose: a Start
    /// Page for the way to the tabs, and a site for the answer it waits for.
    let keepsButtons: Bool

    var tabsAreOpen: Bool { navigation.sideTabsAreOpen }

    /// Whether the buttons are out of the way. They stand beside the open
    /// tabs, which one of them closes.
    var buttonsAreAway: Bool { navigation.sideColumnIsAway && !tabsAreOpen && !keepsButtons }

    // MARK: - Actions

    /// Puts the buttons away, and the tabs with them.
    func putButtonsAway() {
        navigation.sideTabsAreOpen = false
        navigation.sideColumnIsAway = true
    }

    /// Puts the buttons away or brings them back.
    func toggleButtons() {
        if buttonsAreAway {
            navigation.sideColumnIsAway = false
        } else {
            putButtonsAway()
        }
    }

    func closeTabs() {
        navigation.sideTabsAreOpen = false
    }
}
