import SwiftUI

/// Routes core destinations into the Apple Settings presentation.
struct BrowserSettingsDestinationRouter: View {
    let destination: BrowserSettingsDestination
    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting
    let cloudSync: BrowserCloudSyncController
    let permissionCenter: BrowserSitePermissionCenter
    let contentBlockingErrorDescription: String?
    /// What this shell can offer a reader who wants to set Crest up again.
    let setupActions: [BrowserAdvancedSetupAction]
    /// How much of the passwords pane this shell puts on the page.
    let passwordLayout: BrowserPasswordSettingsLayout
    var showsMacOSImportRequirement = false
    /// The Settings window's own search field, for a shell that has one.
    var passwordSearchText: Binding<String> = .constant("")
    /// What a shell that keeps the password manager elsewhere does when the pane
    /// is asked for it.
    var managePasswords: (() -> Void)? = nil
    /// Opens the import from another browser on this device, where the shell
    /// offers one.
    var importFromAnotherBrowser: (() -> Void)? = nil
    /// Absent where the shell has no rebindable command table.
    var shortcuts: BrowserShortcutStore? = nil
    var requestedSpaceID: UUID? = nil
    var requestRevision = 0
    /// The Space whose engine pages the feature flags pane shows, or nil
    /// while it is locked.
    var featureFlagsSpace: SpaceModel? = nil
    /// Opens Feature Flags from Advanced, for a shell that lists it there.
    var openFeatureFlags: (() -> Void)? = nil
    /// Opens a sample Peek over Settings, for a shell whose Settings is a tab
    /// Peek can float over.
    var testPeek: (() -> Void)? = nil

    @ViewBuilder
    var body: some View {
        switch destination {
        case .general:
            BrowserGeneralSettingsRoute(browser: browser, spaceAccess: spaceAccess)
        case .tabs:
            BrowserSettingsCoreDestination(destination: .tabs, browser: browser)
        case .search:
            BrowserSearchSettingsPane(browser: browser)
        case .engines:
            #if os(macOS)
                BrowserEngineSettingsPane(core: browser.core)
            #endif
        case .lookAndFeel:
            BrowserLookAndFeelSettingsPane(
                browser: browser, space: browser.shownSpace.map(BrowserSpaceAppearance.init(space:)))
        case .links:
            BrowserLinkSettingsPane(
                browser: browser,
                spaceAccess: spaceAccess,
                testPeek: testPeek
            )
        case .shortcuts:
            #if os(macOS)
                shortcuts.map { shortcuts in
                    BrowserSettingsCoreDestination(
                        destination: .shortcuts, browser: browser,
                        surfaces: BrowserSettingsSurfaceViews(
                            shortcutsView: BrowserShortcutSettingsView(
                                shortcuts: shortcuts, requestedSpaceID: requestedSpaceID,
                                requestRevision: requestRevision
                            )
                        ),
                        wrapsForm: false
                    )
                }
            #endif
        case .spaces:
            BrowserPlatformSpaceSettingsPane(
                browser: browser,
                spaceAccess: spaceAccess,
                dataDeleter: dataDeleter,
                requestedSpaceID: requestedSpaceID,
                requestRevision: requestRevision
            )
        case .sync:
            BrowserSyncSettingsView(browser: browser, cloudSync: cloudSync)
        case .privacy:
            #if os(macOS)
                // Each Space's own privacy is a page of that Space.
                BrowserSystemPrivacySettingsPane(browser: browser, spaceAccess: spaceAccess)
            #else
                BrowserPrivacySettingsPane(
                    browser: browser,
                    spaceAccess: spaceAccess,
                    permissionCenter: permissionCenter
                )
            #endif
        case .adBlocking:
            BrowserAdBlockingSettingsPane(
                browser: browser,
                contentBlockingErrorDescription: contentBlockingErrorDescription
            )
        case .extensions:
            BrowserEngineExtensionSettingsPane(browser: browser, spaceAccess: spaceAccess)
        case .passwords:
            BrowserAutofillSettingsPane(
                browser: browser,
                spaceAccess: spaceAccess,
                layout: passwordLayout,
                searchText: passwordSearchText,
                manage: managePasswords,
                requestedSpaceID: requestedSpaceID,
                requestRevision: requestRevision,
                importFromAnotherBrowser: importFromAnotherBrowser
            )
        case .featureFlags:
            BrowserEngineRegistration.featureFlagsPane(space: featureFlagsSpace, browser: browser)
        case .advanced:
            BrowserAdvancedSettingsPane(
                browser: browser,
                spaceAccess: spaceAccess,
                setupActions: setupActions,
                showsMacOSImportRequirement: showsMacOSImportRequirement,
                openFeatureFlags: openFeatureFlags
            )
        case .about:
            BrowserAboutSettingsPane(browser: browser)
        case .agents:
            #if os(macOS)
                BrowserAgentsSettingsPane(core: browser.core)
            #else
                MobileDevToolsSettingsPane(core: browser.core)
            #endif
        default:
            EmptyView()
        }
    }
}
