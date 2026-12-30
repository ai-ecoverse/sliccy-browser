import SwiftUI

/// The list Settings opens on where it shows one page at a time: this build,
/// then every page that matches the search.
struct MobileBrowserSettingsPageList<Row: View>: View {
    // MARK: - Variables

    @Binding var searchText: String
    /// The read model whose engines say which pages exist.
    let state: CoreState
    /// The page last open, which the list comes back to, or none at first,
    /// when the list starts at its top.
    let lastOpened: BrowserSettingsDestination?
    @ViewBuilder let row: (BrowserSettingsDestination) -> Row

    @Environment(\.locale) private var locale

    /// Whether this list has been on screen. From then on the stack it is in
    /// keeps its place under a page, and only a new list has to find it.
    @State private var hasAppeared = false

    private var destinations: [BrowserSettingsDestination] {
        BrowserSettingsDestination.visible(matching: searchText, locale: locale, in: state)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        ScrollViewReader { scroll in
            List {
                Section {
                    MobileSettingsBuildHeader()
                }
                #if SLICCY_INTUNE
                    SliccyWorkAccountSection()
                #endif
                Section {
                    ForEach(destinations) { destination in
                        row(destination)
                            .accessibilityIdentifier(BrowserMobileAccessibilityID.settingsDestination(destination))
                    }
                }
            }
            .onAppear {
                if !hasAppeared, let lastOpened { scroll.scrollTo(lastOpened.id) }
                hasAppeared = true
            }
        }
        .navigationTitle("Settings")
        .searchable(text: $searchText, prompt: "Search settings")
    }
}
