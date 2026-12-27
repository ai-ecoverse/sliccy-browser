import SwiftUI

/// The Space's own controls, laid out by whoever holds them: the floating
/// capsule, or the system toolbar where the controls move out of the chrome.
struct MobileSpaceActionButtons: View {
    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let configuration: MobileSpaceActionsConfiguration

    var body: some View {
        privateBrowsingButton
        libraryButton
        settingsButton
    }

    /// The controls as items of a system toolbar at `placement`, each folding
    /// into the bar's overflow menu at its own rank as the bar runs out of room.
    @ToolbarContentBuilder
    func toolbarItems(placement: ToolbarItemPlacement) -> some ToolbarContent {
        ToolbarItem(placement: placement) { privateBrowsingButton }
            .collapsing(at: .privateBrowsing)
        ToolbarItem(placement: placement) { libraryButton }
            .collapsing(at: .library)
        ToolbarItem(placement: placement) { settingsButton }
            .collapsing(at: .settings)
    }

    private var privateBrowsingButton: some View {
        MobileSpacePrivateBrowsingButton(
            isPrivateBrowsing: browser.isPrivateBrowsing,
            accentColor: selectedAccentColor,
            action: configuration.togglePrivateBrowsing
        )
    }

    private var libraryButton: some View {
        MobileSpaceLibraryButton(
            isOpen: configuration.libraryIsOpen,
            downloads: downloads,
            newDownloads: newDownloads,
            badgeColor: downloadBadgeColor,
            toggle: configuration.toggleLibrary,
            open: configuration.openLibraryList,
            recordFrame: configuration.recordLibraryButtonFrame
        )
    }

    private var settingsButton: some View {
        MobileSpaceSettingsButton(action: configuration.showSettings)
    }

    private var downloads: [DownloadState] {
        guard let profileID = browser.shownSpace?.profileID else { return [] }
        return pages.downloadCenter.items(for: profileID)
    }

    private var newDownloads: [DownloadState] {
        guard let profileID = browser.shownSpace?.profileID else { return [] }
        return pages.downloadCenter.unacknowledgedItems(for: profileID)
    }

    private var selectedAccentColor: Color {
        browser.shownSpace?.settings.paint.primary.color ?? CrestBrandTheme.accent
    }

    private var downloadBadgeColor: Color {
        downloads.badgeTint(otherwise: selectedAccentColor)
    }
}
