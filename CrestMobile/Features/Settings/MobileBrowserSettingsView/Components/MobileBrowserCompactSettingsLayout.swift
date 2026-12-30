import SwiftUI

/// Settings in the sheet a narrow window shows them in, as a stack of its own.
struct MobileBrowserCompactSettingsLayout: View {
    // MARK: - Variables

    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting
    @Bindable var state: MobileBrowserSettingsState
    let dismiss: (() -> Void)?

    // MARK: - Actions - Drawing

    var body: some View {
        NavigationStack(path: $state.path) {
            MobileBrowserSettingsPageList(
                searchText: $state.searchText,
                state: browser.core.state,
                lastOpened: state.lastOpened
            ) { destination in
                NavigationLink(value: destination) {
                    MobileSettingsDestinationRow(destination: destination)
                }
            }
            .toolbar { MobileBrowserSettingsToolbar(dismiss: dismiss) }
            .navigationDestination(for: BrowserSettingsDestination.self) { destination in
                MobileBrowserSettingsDestinationPage(
                    destination: destination,
                    browser: browser,
                    pages: pages,
                    spaceAccess: spaceAccess,
                    dataDeleter: dataDeleter
                )
                .navigationTitle(Text(destination.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { MobileBrowserSettingsToolbar(dismiss: dismiss) }
            }
        }
    }
}
