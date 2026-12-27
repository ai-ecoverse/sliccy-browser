import SwiftUI

struct BrowserSettingsCoreDestination: View {
    // MARK: - Variables

    let destination: BrowserSettingsDestination
    let browser: BrowserStore
    var surfaces = BrowserSettingsSurfaceViews()
    var openDestination: (SettingsDestination) -> Void = { _ in }
    var openSpace: ((UUID, SettingsSpaceTab) -> Void)? = nil
    var wrapsForm = true

    @Environment(\.browserSidebarWidgetRuntime) private var sidebarWidgets
    @Environment(\.deviceFolds) private var deviceFolds

    // MARK: - Actions - Drawing

    var body: some View {
        var surfaces = surfaces
        surfaces.browser = browser
        surfaces.widgetRuntime = sidebarWidgets
        return BrowserSettingsCorePage(
            destination: destination,
            core: browser.core,
            question: SettingsPageContent(
                destination: destination, workspaceID: browser.family.workspaceID, systemFeatures: systemFeatures,
                windowID: browser.windowID
            ),
            surfaces: surfaces,
            openDestination: openDestination,
            openSpace: openSpace,
            wrapsForm: wrapsForm
        )
        // A page asks its question once, so learning that the device folds
        // asks again.
        .id(deviceFolds)
    }

    private var systemFeatures: [OperatingSystemFeature] {
        var features: [OperatingSystemFeature] = []
        if BrowserPageTranslation.canTranslateAutomatically { features.append(.automaticTranslation) }
        if deviceFolds { features.append(.foldingDisplay) }
        return features
    }
}

extension EnvironmentValues {
    /// Whether the device folds, and so has an outer display with settings of
    /// its own.
    @Entry var deviceFolds = false
}
