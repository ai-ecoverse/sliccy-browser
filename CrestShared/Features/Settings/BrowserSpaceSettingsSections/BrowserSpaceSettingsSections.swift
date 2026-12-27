import SwiftUI

/// One Space's settings on touch: browsing, the lock, and deletion. The
/// desktop spreads the same sections over a Space's Settings pages.
///
/// This is a run of `Section`s rather than a `Form`, so the shell's own
/// container holds them.
struct BrowserSpaceSettingsSections: View {
    let browser: BrowserStore
    let space: SpaceModel
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting
    /// Where the Space's downloads go, for a shell that lets the person choose.
    var downloads: BrowserSpaceDownloadSettings?
    var dismissKeyboard: @MainActor () -> Void = {}

    var body: some View {
        BrowserSettingsCorePage(
            destination: .spaces, core: browser.core,
            question: SettingsSpaceTabContent(
                tab: .browsing, workspaceID: browser.profileSettingsBrowser.family.workspaceID,
                spaceID: space.id, systemFeatures: []
            ),
            surfaces: BrowserSettingsSurfaceViews(
                previewSpace: nil, widgetRuntime: nil,
                browser: browser, space: space, dismissKeyboard: dismissKeyboard
            ),
            wrapsForm: false
        )
        .id(space.id)

        BrowserSpaceAccessPolicySection(
            browser: browser,
            space: space,
            spaceAccess: spaceAccess
        )

        if let downloads { BrowserSpaceDownloadsSection(settings: downloads) }

        BrowserSpaceDeletionSection(
            browser: browser,
            spaceID: space.id,
            dataDeleter: dataDeleter
        )
    }
}
