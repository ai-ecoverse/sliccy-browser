import Foundation

/// Whether the person turned the Now Playing widget off, as the settings
/// stored it in defaults before the core owned the choice.
@MainActor
enum BrowserLegacyNowPlayingChoice {
    // MARK: - Static Variables

    /// The names of the widgets turned off.
    static let key = ProductContainer.setting("crest.sidebar-widgets.disabled-kind-identifiers")

    // MARK: - Actions - Moving

    /// Moves the choice into the core once. The defaults forget it as soon as
    /// the core has it, so a later change in Settings stands.
    static func move(
        for environment: BrowserLaunchEnvironment, into browser: BrowserStore, standard: UserDefaults = .standard
    ) {
        guard let defaults = BrowserLegacyDeviceDefaults.defaults(for: environment, standard: standard),
            let names = defaults.stringArray(forKey: key)
        else { return }
        guard
            !names.contains(SidebarWidgetKind.nowPlaying.name)
                || browser.sendAppPreferences(
                    SetAppPreferenceSwitch(
                        workspaceID: browser.family.workspaceID, choice: .showsNowPlaying, isOn: false))
        else { return }
        defaults.removeObject(forKey: key)
    }
}
