import SwiftUI

struct BrowserSettingsControlView: View {
    // MARK: - Variables

    let row: SettingsRow
    let presenter: BrowserSettingsPagePresenter
    let surfaces: BrowserSettingsSurfaceViews
    let openDestination: (SettingsDestination) -> Void
    let openSpace: ((UUID, SettingsSpaceTab) -> Void)?

    private struct ChoiceIndex: Hashable, Identifiable {
        let id: Int
    }

    // MARK: - Actions - Drawing

    var body: some View {
        row.control.drawn(by: self)
            .crestAccessibilityIdentifier(row.style.showsReset ? nil : row.item.accessibilityIdentifier)
            .disabled(!row.isEnabled)
    }
}

extension BrowserSettingsControlView: SettingsControlDrawing {
    @ViewBuilder
    func settingsSwitchControl(_ value: SettingsSwitchControl) -> some View {
        let binding = Binding(get: { value.isOn }, set: { _ in presenter.commit(value.toggle) })
        if row.style.showsReset {
            CrestSettingRow(LocalizedStringKey(row.title), setting: resettable, wrapsTitle: true) {
                Toggle(row.title, isOn: binding)
                    .labelsHidden()
                    .crestAccessibilityIdentifier(row.item.accessibilityIdentifier)
            }
        } else {
            Toggle(isOn: binding) {
                Text(row.title)
                if let subtitle = row.subtitle { Text(subtitle) }
            }
        }
    }

    @ViewBuilder
    func settingsMenuControl(_ value: SettingsMenuControl) -> some View {
        if row.style.isSpaceChoice, let dismissKeyboard = surfaces.dismissKeyboard,
            let selected = value.options.firstIndex(where: \.isSelected),
            let identifier = row.item.accessibilityIdentifier
        {
            BrowserSpaceBrowsingPreferencePicker(
                title: LocalizedStringKey(row.title),
                presentation: BrowserPlatformSearchEnginePresentation.pickerStyle,
                selection: Binding(
                    get: { ChoiceIndex(id: selected) },
                    set: { presenter.commit(value.options[$0.id].select) }
                ),
                choices: value.options.indices.map { ChoiceIndex(id: $0) },
                choiceTitle: { value.options[$0.id].title },
                accessibilityIdentifier: identifier,
                dismissKeyboard: dismissKeyboard,
                choiceLabel: { Text(value.options[$0.id].title) },
                selectedValue: { Text(value.options[selected].title).foregroundStyle(.secondary) }
            )
        } else if row.style.showsReset {
            CrestSettingRow(LocalizedStringKey(row.title), setting: resettable) {
                picker(value.options)
                    .labelsHidden()
                    .fixedSize()
                    .crestAccessibilityIdentifier(row.item.accessibilityIdentifier)
            }
        } else {
            picker(value.options)
        }
    }

    @ViewBuilder
    func settingsSegmentedControl(_ value: SettingsSegmentedControl) -> some View {
        if row.style.showsReset, let note = row.note, note.keepsRoom {
            let selected = value.options.first(where: \.isSelected)?.title ?? ""
            CrestCustomizedChoiceRow(
                title: LocalizedStringKey(row.title), setting: resettable, note: Text(note.text),
                isCustomized: note.applies
            ) {
                picker(value.options)
                    .accessibilityValue(note.applies ? Text("\(selected), customized") : Text(selected))
                    .crestAccessibilityIdentifier(row.item.accessibilityIdentifier)
            }
        } else if row.style.showsReset {
            CrestSettingRow(LocalizedStringKey(row.title), setting: resettable) {
                HStack(spacing: CrestSpacing.small) {
                    if let note = row.note { Text(note.text).foregroundStyle(.secondary) }
                    picker(value.options)
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        .crestAccessibilityIdentifier(row.item.accessibilityIdentifier)
                }
            }
        } else {
            picker(value.options).pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    func settingsNumberControl(_ value: SettingsNumberControl) -> some View {
        BrowserSettingsNumberView(row: row, number: value, presenter: presenter)
    }

    @ViewBuilder
    func settingsActionControl(_ value: SettingsActionControl) -> some View {
        if row.item == .testPeek {
            if let testPeek = surfaces.testPeek {
                Button(value.title, systemImage: "rectangle.on.rectangle", action: testPeek)
                    .buttonStyle(.bordered)
            }
        } else if let label = surfaces.actionLabel?(row.item, value.title) {
            label
        } else if row.item == .archiveCurrentTabsNow,
            let browser = surfaces.browser, browser.isTemporaryWorkspace, let space = surfaces.space
        {
            Button(value.title) { browser.cleanupCurrentTabs(in: space.id) }
        } else {
            Button(role: value.isDestructive ? .destructive : nil) {
                presenter.commit(value.action)
            } label: {
                if let symbol = value.symbol {
                    Label(value.title, systemImage: symbol)
                } else {
                    Text(value.title)
                }
            }
        }
    }

    @ViewBuilder
    func settingsDestinationControl(_ value: SettingsDestinationControl) -> some View {
        Button {
            openDestination(value.destination)
        } label: {
            LabeledContent {
                CrestFormDisclosureChevron()
            } label: {
                if let symbol = value.symbol {
                    Label(row.title, systemImage: symbol)
                } else {
                    Text(row.title)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    func settingsLinkControl(_ value: SettingsLinkControl) -> some View {
        if let link = surfaces.linkLabel?(row.item, row.title) {
            link
        } else {
            Button(row.title) { presenter.commit(value.open) }
        }
    }

    @ViewBuilder
    func settingsSpaceLinksControl(_ value: SettingsSpaceLinksControl) -> some View {
        ForEach(value.links, id: \.spaceID) { link in
            Button {
                openSpace?(link.spaceID, link.tab)
            } label: {
                LabeledContent {
                    CrestFormDisclosureChevron()
                } label: {
                    Label {
                        Text(link.name)
                    } icon: {
                        if let space = surfaces.browser?.spaceModel(link.spaceID) {
                            BrowserSpaceIdentityIcon(space: space, size: 18)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(link.accessibilityIdentifier)
        }
    }

    @ViewBuilder
    func settingsSurfaceControl(_ value: SettingsSurfaceControl) -> some View {
        value.surface.drawn(by: surfaces)
    }

    private var resettable: CrestResettableSetting {
        CrestResettableSetting(title: LocalizedStringKey(row.title), isDefault: row.reset == nil) {
            if let reset = row.reset { presenter.commit(reset) }
        }
    }

    private func picker(_ options: [SettingsOption]) -> some View {
        Picker(
            selection: Binding(
                get: { options.firstIndex(where: \.isSelected) },
                set: { index in
                    guard let index, options.indices.contains(index) else { return }
                    surfaces.dismissKeyboard?()
                    presenter.commit(options[index].select)
                }
            )
        ) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                if let provider = option.provider {
                    BrowserSearchProviderIdentityLabel(
                        provider: provider,
                        profileID: (surfaces.space ?? surfaces.browser?.shownSpace)?.profileID,
                        title: option.title
                    )
                    .tag(Optional(index))
                } else if let icon = option.icon {
                    icon.drawn(
                        by: BrowserSettingsOptionLabel(title: option.title, browser: surfaces.browser, option: option)
                    )
                    .tag(Optional(index))
                } else {
                    Text(option.title).tag(Optional(index))
                }
            }
        } label: {
            Text(row.title)
            if let subtitle = row.subtitle { Text(subtitle) }
        }
    }
}

@MainActor
protocol SettingsControlDrawing {
    associatedtype SettingsActionControlView: View
    associatedtype SettingsDestinationControlView: View
    associatedtype SettingsLinkControlView: View
    associatedtype SettingsMenuControlView: View
    associatedtype SettingsNumberControlView: View
    associatedtype SettingsSegmentedControlView: View
    associatedtype SettingsSpaceLinksControlView: View
    associatedtype SettingsSurfaceControlView: View
    associatedtype SettingsSwitchControlView: View

    func settingsActionControl(_ value: SettingsActionControl) -> SettingsActionControlView
    func settingsDestinationControl(_ value: SettingsDestinationControl) -> SettingsDestinationControlView
    func settingsLinkControl(_ value: SettingsLinkControl) -> SettingsLinkControlView
    func settingsMenuControl(_ value: SettingsMenuControl) -> SettingsMenuControlView
    func settingsNumberControl(_ value: SettingsNumberControl) -> SettingsNumberControlView
    func settingsSegmentedControl(_ value: SettingsSegmentedControl) -> SettingsSegmentedControlView
    func settingsSpaceLinksControl(_ value: SettingsSpaceLinksControl) -> SettingsSpaceLinksControlView
    func settingsSurfaceControl(_ value: SettingsSurfaceControl) -> SettingsSurfaceControlView
    func settingsSwitchControl(_ value: SettingsSwitchControl) -> SettingsSwitchControlView
}

extension SettingsControl {
    @MainActor @ViewBuilder func drawn<Drawer: SettingsControlDrawing>(by drawer: Drawer) -> some View {
        switch self {
        case .settingsActionControl(let value): drawer.settingsActionControl(value)
        case .settingsDestinationControl(let value): drawer.settingsDestinationControl(value)
        case .settingsLinkControl(let value): drawer.settingsLinkControl(value)
        case .settingsMenuControl(let value): drawer.settingsMenuControl(value)
        case .settingsNumberControl(let value): drawer.settingsNumberControl(value)
        case .settingsSegmentedControl(let value): drawer.settingsSegmentedControl(value)
        case .settingsSpaceLinksControl(let value): drawer.settingsSpaceLinksControl(value)
        case .settingsSurfaceControl(let value): drawer.settingsSurfaceControl(value)
        case .settingsSwitchControl(let value): drawer.settingsSwitchControl(value)
        }
    }
}
