import SwiftUI

/// Search on this device: the default search every Space follows unless it
/// chose its own, how the command palette ranks and arranges what it offers
/// and what it learns, then every search provider with its shortcuts and
/// options, the longest list, last.
struct BrowserSearchSettingsPane: View {
    let browser: BrowserStore

    @State private var catalog: BrowserSearchCatalog
    @State private var editing: BrowserSearchProviderDraft?

    init(browser: BrowserStore) {
        self.browser = browser
        _catalog = State(initialValue: BrowserSearchCatalog(core: browser.core))
    }

    var body: some View {
        BrowserSettingsCoreDestination(
            destination: .search, browser: browser,
            surfaces: BrowserSettingsSurfaceViews(
                searchProvidersView: BrowserSearchProvidersSettingsSection(
                    catalog: catalog, profileID: browser.shownSpace?.profileID, editing: $editing
                )
            )
        )
        .sheet(item: $editing) { draft in
            BrowserSearchProviderEditor(draft: draft, catalog: catalog, profileID: browser.shownSpace?.profileID)
        }
    }
}
