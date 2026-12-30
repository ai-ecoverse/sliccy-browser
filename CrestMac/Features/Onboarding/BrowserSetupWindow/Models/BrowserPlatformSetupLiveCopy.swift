import SwiftUI

/// One opening of setup's live copy on the Mac: its window and what the
/// window runs on.
@MainActor
struct BrowserPlatformSetupLiveCopy: Identifiable {
    // MARK: - Variables

    let id = UUID()
    let store: BrowserStore
    let pages: BrowserPagePool
    let chrome = BrowserChromeState(sidebarIsPresented: true)
    let transientBrowsing = BrowserTransientBrowsingCoordinator()
    let spaceSettingsPresentation = BrowserSpaceSettingsPresentationState()

    // MARK: - Initializers

    /// A copy over `store`, whose pages keep no website data. Its core starts
    /// with no layout, so it takes Crest's own, the sidebar on the side this
    /// device keeps it.
    init(store: BrowserStore) {
        self.store = store
        let onRight = BrowserDeviceAppearanceStore.shared.sidebarOnRight
        _ = try? store.core.send(SetAppearanceSwitch(choice: .sidebarOnRight, isOn: onRight))
        _ = try? store.core.send(AdoptDeviceLayout())
        pages = BrowserPagePool(browser: store, usesEphemeralWebsiteDataStores: true)
    }
}
