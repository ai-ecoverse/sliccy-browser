import SwiftUI

/// The native views drawn at Settings surface markers.
@MainActor
struct BrowserSettingsSurfaceViews: SettingsSurfaceDrawing {
    // MARK: - Variables

    var previewSpace: SpaceModel?
    var widgetRuntime: BrowserSidebarWidgetRuntime?
    var browser: BrowserStore?
    var space: SpaceModel?
    var dismissKeyboard: (@MainActor () -> Void)?
    var contentBlockingErrorDescription: String?
    var searchProvidersView: BrowserSearchProvidersSettingsSection?
    var linkLabel: ((SettingsItem, String) -> BrowserAboutSettingsPane.SupportLinkRow?)?
    var actionLabel: ((SettingsItem, String) -> BrowserAdvancedSetupActionButton?)?
    var testPeek: (() -> Void)?
    var linkRoutesView: BrowserLinkRoutingSettingsSection?
    var appIdentityView: BrowserAboutSettingsPane.AppIdentity?
    var releaseNotesView: BrowserAboutSettingsPane.ReleaseNotes?
    var dataPortabilityView: BrowserDataPortabilitySection?
    var appearanceAccentView: BrowserAppearanceAccentRow?
    var downloadSettings: BrowserSpaceDownloadSettings?
    var spaceLockView: BrowserSpaceAccessPolicySection?
    var savedSitePermissionsView: BrowserSavedSitePermissionSection?
    var websiteDataView: BrowserWebsiteDataSection?
    var clearBrowsingDataView: BrowserClearBrowsingDataSection?

    #if os(macOS)
        var shortcutsView: BrowserShortcutSettingsView?
        var systemPermissionsView: BrowserSystemPermissionSettingsSection?
    #endif

    // MARK: - Actions - Sections

    static func wholeSection(_ section: SettingsSection) -> SettingsSurface? {
        let surfaces: [SettingsSection: SettingsSurface] = [
            .defaultBrowser: .defaultBrowser,
            .translationLanguages: .translationLanguages,
            .tidy: .tabTidying,
            .sidebarWidgets: .sidebarWidgets,
            .searchProviders: .searchProviders,
            .systemPermissions: .systemPermissions,
            .importAndExport: .dataPortability,
            .chosenSpacePrivacy: .chosenSpacePrivacy,
            .appIdentity: .appIdentity,
            .softwareUpdates: .softwareUpdates,
            .releaseNotes: .releaseNotes,
            .shortcuts: .shortcuts,
            .spaceLock: .spaceLock,
            .sitePermissions: .savedSitePermissions,
            .websiteData: .websiteData,
            .clearBrowsingData: .clearBrowsingData,
            .adsAndTrackers: .adsAndTrackersFilterLists,
            .regionalFilterLists: .regionalFilterLists,
            .annoyancesFilterLists: .annoyancesFilterLists,
            .filterListUpdates: .filterListUpdates,
            .customFilterLists: .customFilterLists,
            .customFilters: .customFilters,
            .blockingSites: .blockingSites,
            .routing: .linkRoutes,
        ]
        return surfaces[section]
    }

    // MARK: - Actions - Surfaces

    func defaultBrowser() -> some View { BrowserDefaultBrowserSection() }

    func translationLanguages() -> some View { BrowserTranslationLanguagesSettingsSection() }

    func pictureInPicturePreview() -> some View {
        #if os(macOS)
            BrowserPictureInPictureSettingsPreview(previewSpace: previewSpace)
        #else
            EmptyView()
        #endif
    }

    func tabTidying() -> some View { BrowserTidySettingsSection() }

    func sidebarWidgets() -> some View {
        widgetRuntime.map { BrowserSidebarWidgetSettingsSection(runtime: $0) }
    }

    func linkRoutes() -> some View { linkRoutesView }

    func appIdentity() -> some View { appIdentityView }

    func softwareUpdates() -> some View {
        #if os(macOS)
            BrowserSoftwareUpdateSettingsSection()
        #else
            EmptyView()
        #endif
    }

    func releaseNotes() -> some View { releaseNotesView }

    func dataPortability() -> some View { dataPortabilityView }

    func paletteSections() -> some View { BrowserPaletteSectionsSettingsRows(preferences: .shared) }

    func searchProviders() -> some View { searchProvidersView }

    func adsAndTrackersFilterLists() -> some View { filterLists(.ads) }

    func regionalFilterLists() -> some View { filterLists(.regional) }

    func annoyancesFilterLists() -> some View { filterLists(.annoyances) }

    @ViewBuilder
    func filterListUpdates() -> some View {
        if let core = browser?.core {
            BrowserFilterListUpdateSettingsSection(core: core).disabled(blockingIsOff)
        }
    }

    @ViewBuilder
    func customFilterLists() -> some View {
        if let core = browser?.core {
            BrowserCustomFilterListsSettingsSection(core: core).disabled(blockingIsOff)
        }
    }

    @ViewBuilder
    func customFilters() -> some View {
        if let core = browser?.core {
            BrowserCustomFiltersSettingsSection(core: core).disabled(blockingIsOff)
        }
    }

    @ViewBuilder
    func blockingSites() -> some View {
        if let core = browser?.core {
            BrowserBlockingSitesSettingsSection(core: core).disabled(blockingIsOff)
        }
    }

    func shortcuts() -> some View {
        #if os(macOS)
            shortcutsView
        #else
            EmptyView()
        #endif
    }

    func engineFeatureFlags() -> EmptyView { EmptyView() }

    func lookAndFeelPreview() -> EmptyView { EmptyView() }

    func addressBarPlacement() -> EmptyView { EmptyView() }

    /// Only the desktop app picks its layout in Settings; the Mac has the editor.
    func windowLayout() -> EmptyView { EmptyView() }

    func spaceIconDisplay() -> EmptyView { EmptyView() }

    func appearanceAccent() -> some View { appearanceAccentView }

    func appIcon() -> EmptyView { EmptyView() }

    @ViewBuilder
    func downloadLocation() -> some View {
        if let downloadSettings {
            BrowserSpaceDownloadsSection(settings: downloadSettings).locationRows
        }
    }

    func spaceLock() -> some View { spaceLockView }

    func systemPermissions() -> some View {
        #if os(macOS)
            systemPermissionsView
        #else
            EmptyView()
        #endif
    }

    func chosenSpacePrivacy() -> EmptyView { EmptyView() }

    func spaceExtensions() -> EmptyView { EmptyView() }

    func savedSitePermissions() -> some View { savedSitePermissionsView }

    func websiteData() -> some View { websiteDataView }

    func clearBrowsingData() -> some View { clearBrowsingDataView }

    @ViewBuilder
    private func filterLists(_ group: FilterListGroup) -> some View {
        if let core = browser?.core {
            BrowserFilterListGroupSettingsSection(core: core, group: group)
        }
    }

    private var blockingIsOff: Bool {
        browser?.core.state.filterLists.level.blocksContent == false
    }
}

@MainActor
protocol SettingsSurfaceDrawing {
    associatedtype DefaultBrowserView: View
    associatedtype TranslationLanguagesView: View
    associatedtype PictureInPicturePreviewView: View
    associatedtype TabTidyingView: View
    associatedtype SidebarWidgetsView: View
    associatedtype LinkRoutesView: View
    associatedtype AppIdentityView: View
    associatedtype SoftwareUpdatesView: View
    associatedtype ReleaseNotesView: View
    associatedtype DataPortabilityView: View
    associatedtype PaletteSectionsView: View
    associatedtype SearchProvidersView: View
    associatedtype AdsAndTrackersFilterListsView: View
    associatedtype RegionalFilterListsView: View
    associatedtype AnnoyancesFilterListsView: View
    associatedtype FilterListUpdatesView: View
    associatedtype CustomFilterListsView: View
    associatedtype CustomFiltersView: View
    associatedtype BlockingSitesView: View
    associatedtype ShortcutsView: View
    associatedtype EngineFeatureFlagsView: View
    associatedtype LookAndFeelPreviewView: View
    associatedtype AddressBarPlacementView: View
    associatedtype SpaceIconDisplayView: View
    associatedtype AppearanceAccentView: View
    associatedtype AppIconView: View
    associatedtype DownloadLocationView: View
    associatedtype SpaceLockView: View
    associatedtype SystemPermissionsView: View
    associatedtype ChosenSpacePrivacyView: View
    associatedtype SpaceExtensionsView: View
    associatedtype SavedSitePermissionsView: View
    associatedtype WebsiteDataView: View
    associatedtype ClearBrowsingDataView: View
    associatedtype WindowLayoutView: View

    func defaultBrowser() -> DefaultBrowserView
    func translationLanguages() -> TranslationLanguagesView
    func pictureInPicturePreview() -> PictureInPicturePreviewView
    func tabTidying() -> TabTidyingView
    func sidebarWidgets() -> SidebarWidgetsView
    func linkRoutes() -> LinkRoutesView
    func appIdentity() -> AppIdentityView
    func softwareUpdates() -> SoftwareUpdatesView
    func releaseNotes() -> ReleaseNotesView
    func dataPortability() -> DataPortabilityView
    func paletteSections() -> PaletteSectionsView
    func searchProviders() -> SearchProvidersView
    func adsAndTrackersFilterLists() -> AdsAndTrackersFilterListsView
    func regionalFilterLists() -> RegionalFilterListsView
    func annoyancesFilterLists() -> AnnoyancesFilterListsView
    func filterListUpdates() -> FilterListUpdatesView
    func customFilterLists() -> CustomFilterListsView
    func customFilters() -> CustomFiltersView
    func blockingSites() -> BlockingSitesView
    func shortcuts() -> ShortcutsView
    func engineFeatureFlags() -> EngineFeatureFlagsView
    func lookAndFeelPreview() -> LookAndFeelPreviewView
    func addressBarPlacement() -> AddressBarPlacementView
    func spaceIconDisplay() -> SpaceIconDisplayView
    func appearanceAccent() -> AppearanceAccentView
    func appIcon() -> AppIconView
    func downloadLocation() -> DownloadLocationView
    func spaceLock() -> SpaceLockView
    func systemPermissions() -> SystemPermissionsView
    func chosenSpacePrivacy() -> ChosenSpacePrivacyView
    func spaceExtensions() -> SpaceExtensionsView
    func savedSitePermissions() -> SavedSitePermissionsView
    func websiteData() -> WebsiteDataView
    func clearBrowsingData() -> ClearBrowsingDataView
    func windowLayout() -> WindowLayoutView
}

extension SettingsSurface {
    @MainActor @ViewBuilder func drawn<Drawer: SettingsSurfaceDrawing>(by drawer: Drawer) -> some View {
        switch visit(with: SettingsSurfaceDrawingMemberVisitor()) {
        case .defaultBrowser: drawer.defaultBrowser()
        case .translationLanguages: drawer.translationLanguages()
        case .pictureInPicturePreview: drawer.pictureInPicturePreview()
        case .tabTidying: drawer.tabTidying()
        case .sidebarWidgets: drawer.sidebarWidgets()
        case .linkRoutes: drawer.linkRoutes()
        case .appIdentity: drawer.appIdentity()
        case .softwareUpdates: drawer.softwareUpdates()
        case .releaseNotes: drawer.releaseNotes()
        case .dataPortability: drawer.dataPortability()
        case .paletteSections: drawer.paletteSections()
        case .searchProviders: drawer.searchProviders()
        case .adsAndTrackersFilterLists: drawer.adsAndTrackersFilterLists()
        case .regionalFilterLists: drawer.regionalFilterLists()
        case .annoyancesFilterLists: drawer.annoyancesFilterLists()
        case .filterListUpdates: drawer.filterListUpdates()
        case .customFilterLists: drawer.customFilterLists()
        case .customFilters: drawer.customFilters()
        case .blockingSites: drawer.blockingSites()
        case .shortcuts: drawer.shortcuts()
        case .engineFeatureFlags: drawer.engineFeatureFlags()
        case .lookAndFeelPreview: drawer.lookAndFeelPreview()
        case .addressBarPlacement: drawer.addressBarPlacement()
        case .spaceIconDisplay: drawer.spaceIconDisplay()
        case .appearanceAccent: drawer.appearanceAccent()
        case .appIcon: drawer.appIcon()
        case .downloadLocation: drawer.downloadLocation()
        case .spaceLock: drawer.spaceLock()
        case .systemPermissions: drawer.systemPermissions()
        case .chosenSpacePrivacy: drawer.chosenSpacePrivacy()
        case .spaceExtensions: drawer.spaceExtensions()
        case .savedSitePermissions: drawer.savedSitePermissions()
        case .websiteData: drawer.websiteData()
        case .clearBrowsingData: drawer.clearBrowsingData()
        case .windowLayout: drawer.windowLayout()
        }
    }
}

// The fixed set bridges to exhaustive drawing through its generated visitor.
private enum SettingsSurfaceDrawingMember {
    case defaultBrowser
    case translationLanguages
    case pictureInPicturePreview
    case tabTidying
    case sidebarWidgets
    case linkRoutes
    case appIdentity
    case softwareUpdates
    case releaseNotes
    case dataPortability
    case paletteSections
    case searchProviders
    case adsAndTrackersFilterLists
    case regionalFilterLists
    case annoyancesFilterLists
    case filterListUpdates
    case customFilterLists
    case customFilters
    case blockingSites
    case shortcuts
    case engineFeatureFlags
    case lookAndFeelPreview
    case addressBarPlacement
    case spaceIconDisplay
    case appearanceAccent
    case appIcon
    case downloadLocation
    case spaceLock
    case systemPermissions
    case chosenSpacePrivacy
    case spaceExtensions
    case savedSitePermissions
    case websiteData
    case clearBrowsingData
    case windowLayout
}

private struct SettingsSurfaceDrawingMemberVisitor: SettingsSurfaceVisitor {
    func defaultBrowser() -> SettingsSurfaceDrawingMember { .defaultBrowser }
    func translationLanguages() -> SettingsSurfaceDrawingMember { .translationLanguages }
    func pictureInPicturePreview() -> SettingsSurfaceDrawingMember { .pictureInPicturePreview }
    func tabTidying() -> SettingsSurfaceDrawingMember { .tabTidying }
    func sidebarWidgets() -> SettingsSurfaceDrawingMember { .sidebarWidgets }
    func linkRoutes() -> SettingsSurfaceDrawingMember { .linkRoutes }
    func appIdentity() -> SettingsSurfaceDrawingMember { .appIdentity }
    func softwareUpdates() -> SettingsSurfaceDrawingMember { .softwareUpdates }
    func releaseNotes() -> SettingsSurfaceDrawingMember { .releaseNotes }
    func dataPortability() -> SettingsSurfaceDrawingMember { .dataPortability }
    func paletteSections() -> SettingsSurfaceDrawingMember { .paletteSections }
    func searchProviders() -> SettingsSurfaceDrawingMember { .searchProviders }
    func adsAndTrackersFilterLists() -> SettingsSurfaceDrawingMember { .adsAndTrackersFilterLists }
    func regionalFilterLists() -> SettingsSurfaceDrawingMember { .regionalFilterLists }
    func annoyancesFilterLists() -> SettingsSurfaceDrawingMember { .annoyancesFilterLists }
    func filterListUpdates() -> SettingsSurfaceDrawingMember { .filterListUpdates }
    func customFilterLists() -> SettingsSurfaceDrawingMember { .customFilterLists }
    func customFilters() -> SettingsSurfaceDrawingMember { .customFilters }
    func blockingSites() -> SettingsSurfaceDrawingMember { .blockingSites }
    func shortcuts() -> SettingsSurfaceDrawingMember { .shortcuts }
    func engineFeatureFlags() -> SettingsSurfaceDrawingMember { .engineFeatureFlags }
    func lookAndFeelPreview() -> SettingsSurfaceDrawingMember { .lookAndFeelPreview }
    func addressBarPlacement() -> SettingsSurfaceDrawingMember { .addressBarPlacement }
    func spaceIconDisplay() -> SettingsSurfaceDrawingMember { .spaceIconDisplay }
    func appearanceAccent() -> SettingsSurfaceDrawingMember { .appearanceAccent }
    func appIcon() -> SettingsSurfaceDrawingMember { .appIcon }
    func downloadLocation() -> SettingsSurfaceDrawingMember { .downloadLocation }
    func spaceLock() -> SettingsSurfaceDrawingMember { .spaceLock }
    func systemPermissions() -> SettingsSurfaceDrawingMember { .systemPermissions }
    func chosenSpacePrivacy() -> SettingsSurfaceDrawingMember { .chosenSpacePrivacy }
    func spaceExtensions() -> SettingsSurfaceDrawingMember { .spaceExtensions }
    func savedSitePermissions() -> SettingsSurfaceDrawingMember { .savedSitePermissions }
    func websiteData() -> SettingsSurfaceDrawingMember { .websiteData }
    func clearBrowsingData() -> SettingsSurfaceDrawingMember { .clearBrowsingData }
    func windowLayout() -> SettingsSurfaceDrawingMember { .windowLayout }
}
