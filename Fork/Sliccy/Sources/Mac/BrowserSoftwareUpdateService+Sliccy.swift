#if SLICCY && os(macOS)
    import Foundation
    import Observation

    /// The App Store and TestFlight update Sliccy Browser, so its updater has
    /// nothing to check and ships without Sparkle. It keeps the members the
    /// rest of the Mac app reads, and never finds an update.
    @MainActor
    @Observable
    final class BrowserSoftwareUpdateService {
        // MARK: - Variables

        let model: BrowserSoftwareUpdateModel
        let widgetSource: BrowserSoftwareUpdateWidgetSource
        let isEnabled = false
        let channel = BrowserSoftwareUpdateChannel.stable

        // MARK: - Initializers

        init(
            isEnabled: Bool, preferences: UserDefaults? = nil, defaultChannel: BrowserSoftwareUpdateChannel? = nil,
            feedURLOverride: URL? = nil
        ) {
            let widgetSource = BrowserSoftwareUpdateWidgetSource()
            self.widgetSource = widgetSource
            model = BrowserSoftwareUpdateModel(widgetSource: widgetSource)
        }

        // MARK: - Actions - Checking

        func checkForUpdates() {}

        func applicationDidBecomeActive() {}

        // MARK: - Actions - Fixtures

        func presentIsolatedSidebarWidgetFixture(_ description: String) {}
    }
#endif
