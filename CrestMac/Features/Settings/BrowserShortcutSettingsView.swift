import SwiftUI

struct BrowserShortcutSettingsView: View {
    @Environment(\.browserSettingsTabState) private var tabState
    @State private var model: BrowserShortcutSettingsModel

    init(shortcuts: BrowserShortcutStore) {
        self.init(model: BrowserShortcutSettingsModel(shortcuts: shortcuts))
    }

    init(model: BrowserShortcutSettingsModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        BrowserShortcutSettingsContent(model: tabState?.retainShortcuts(model) ?? model)
    }
}

private struct BrowserShortcutSettingsContent: View {
    @Bindable var model: BrowserShortcutSettingsModel
    @State private var showsResetConfirmation = false
    @State private var isNarrow = false

    /// Whether pressing one of the keys listed can change it, which none of
    /// the system's own can be.
    private var takesKeys: Bool { model.filter != .setBySystem }

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.medium) {
            BrowserShortcutSettingsControls(
                model: model, isNarrow: isNarrow, requestReset: { showsResetConfirmation = true })

            CrestFillingSegmentedPicker(
                title: LocalizedStringKey(SettingsLabel.showShortcuts.text.key), choices: ShortcutFilter.all,
                selection: $model.filter
            ) { filter in
                String(localized: filter.title)
            }
            .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.filter)

            BrowserShortcutList(model: model, isNarrow: isNarrow)

            if takesKeys {
                Text((model.recording == nil ? SettingsLabel.shortcutGuidance : .shortcutWaitGuidance).text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: BrowserSettingsLayout.formColumnWidth, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Bool.self) {
            $0.size.width < BrowserShortcutSettingsMetrics.narrowPageWidth
        } action: {
            isNarrow = $0
        }
        .padding(.vertical, CrestSpacing.extraLarge)
        .padding(.horizontal, BrowserSettingsLayout.formMinimumInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .confirmationDialog(
            SettingsLabel.resetAllShortcutsQuestion.text,
            isPresented: $showsResetConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                SettingsLabel.resetCrestShortcuts.text,
                role: .destructive,
                action: model.resetAll
            )
        } message: {
            Text(SettingsLabel.resetAllShortcutsMessage.text)
        }
        .onChange(of: model.announcement) { _, announcement in
            if let announcement { AccessibilityNotification.Announcement(announcement.text).post() }
        }
        .onDisappear { model.disappear() }
    }
}

#if DEBUG
    #Preview("Shortcuts") {
        BrowserShortcutSettingsView(shortcuts: BrowserShortcutStore())
            .frame(width: 720, height: 640)
            .background(CrestBrandTheme.canvas)
    }
#endif
