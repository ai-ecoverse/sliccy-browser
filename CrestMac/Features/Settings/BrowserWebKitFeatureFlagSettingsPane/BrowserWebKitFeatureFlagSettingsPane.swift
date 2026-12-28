import SwiftUI

struct BrowserWebKitFeatureFlagSettingsPane: View {
    let store: BrowserWebKitFeatureFlagStore
    let browser: BrowserStore

    @Environment(\.browserSettingsTabState) private var tabState
    @State private var localFilter = BrowserWebKitFeatureFlagFilter()
    private var filter: BrowserWebKitFeatureFlagFilter {
        get { tabState?.featureFilter ?? localFilter }
        nonmutating set {
            if let tabState { tabState.featureFilter = newValue } else { localFilter = newValue }
        }
    }
    @State private var showsResetConfirmation = false

    var body: some View {
        Group {
            if let availabilityFailure = store.availabilityFailure {
                ContentUnavailableView(
                    "Feature Flags Unavailable",
                    systemImage: "flag.slash",
                    description: Text(availabilityFailure)
                )
            } else {
                content
            }
        }
        .confirmationDialog(
            "Reset every WebKit feature flag?",
            isPresented: $showsResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset All Feature Flags", role: .destructive) {
                store.resetAll()
            }
        } message: {
            Text(
                "Crest will restore its performance defaults and stop overriding every other WebKit feature."
            )
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.medium) {
            BrowserWebKitPerformanceSettings(store: store, browser: browser)

            if store.requiresRestart {
                Label(
                    "Restart Crest to apply these changes.",
                    systemImage: "arrow.clockwise.circle.fill"
                )
                .font(.footnote)
                .foregroundStyle(CrestColor.warning)
                .accessibilityIdentifier("webkit-feature-restart-notice")
            }

            BrowserWebKitFeatureFlagControls(
                filter: Binding(get: { filter }, set: { filter = $0 }),
                statuses: store.availableStatuses,
                categories: store.availableCategories,
                canReset: store.hasOverrides,
                requestReset: { showsResetConfirmation = true }
            )

            BrowserWebKitFeatureFlagList(
                groups: groups,
                searchText: filter.searchText,
                store: store
            )

            Text(resultSummary)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: BrowserSettingsLayout.formColumnWidth, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, 20)
        .padding(.horizontal, BrowserSettingsLayout.formMinimumInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var groups: [BrowserWebKitFeatureFlagGroup] {
        filter.groups(from: store.features, overrides: store.overrides)
    }

    private var resultSummary: String {
        let visibleCount = groups.reduce(0) { $0 + $1.flags.count }
        let overrideCount = store.activeOverrideCount
        return "Showing \(visibleCount) of \(store.features.count) flags · \(overrideCount) changed"
    }
}

private struct BrowserWebKitPerformanceSettings: View {
    // MARK: - Variables

    @State private var presenter: BrowserSettingsPagePresenter
    let store: BrowserWebKitFeatureFlagStore

    // MARK: - Initializers

    init(store: BrowserWebKitFeatureFlagStore, browser: BrowserStore) {
        self.store = store
        _presenter = State(
            initialValue: BrowserSettingsPagePresenter(
                core: browser.core,
                question: SettingsPageContent(
                    destination: .featureFlags, workspaceID: browser.family.workspaceID,
                    systemFeatures: store.canConfigureAllow120FPS ? [.highFrameRateFeatureFlag] : [],
                    windowID: browser.windowID
                )
            ))
    }

    // MARK: - Actions - Drawing

    var body: some View {
        if let performance = presenter.content?.sections.first(where: { $0.section == .performance }) {
            GroupBox {
                VStack(alignment: .leading, spacing: CrestSpacing.medium) {
                    ForEach(performance.rows, id: \.item) { row in
                        if let subtitle = row.subtitle {
                            VStack(alignment: .leading, spacing: CrestSpacing.extraSmall) {
                                control(row)
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            control(row)
                        }
                    }
                }
                .padding(CrestSpacing.extraSmall)
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                if let title = performance.title { Text(title) }
            }
            .accessibilityIdentifier("webkit-performance-settings")
            .onChange(of: store.backgroundActivity) { store.performancePreferencesChanged() }
            .onChange(of: store.allows120FPS) { store.performancePreferencesChanged() }
        }
    }

    private func control(_ row: SettingsRow) -> some View {
        BrowserSettingsControlView(
            row: row, presenter: presenter,
            surfaces: BrowserSettingsSurfaceViews(previewSpace: nil, widgetRuntime: nil),
            openDestination: { _ in }, openSpace: nil
        )
    }
}
