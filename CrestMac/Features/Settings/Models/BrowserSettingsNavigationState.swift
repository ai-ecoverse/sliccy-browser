import Foundation

struct BrowserSettingsNavigationState: Equatable {
    var selection: BrowserSettingsSidebarItem
    var searchText: String

    init(
        selection: BrowserSettingsSidebarItem = .destination(.general),
        searchText: String = ""
    ) {
        self.selection = selection
        self.searchText = searchText
    }

    var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The destinations the sidebar lists: those `state`'s engines provide,
    /// matching the search. A match inside a page that lives under another
    /// lists the page it lives under.
    @MainActor
    func visibleDestinations(locale: Locale, in state: CoreState) -> [BrowserSettingsDestination] {
        BrowserSettingsDestination.visible(
            matching: searchText, locale: locale, in: state)
    }

    /// The page of every Space whose words the search matches, if any.
    @MainActor
    func matchingSpaceTab(locale: Locale, in state: CoreState) -> BrowserSpaceSettingsTab? {
        guard !query.isEmpty else { return nil }
        return BrowserSpaceSettingsTab.matching(query, locale: locale, in: state)
    }
}
