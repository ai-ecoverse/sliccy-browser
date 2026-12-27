import SwiftUI

/// Looks for a shortcut by words or by pressing its keys, and puts every one
/// back. On a narrow page the buttons stand under the search field, which
/// then has the page's width.
struct BrowserShortcutSettingsControls: View {
    // MARK: - Variables

    @Bindable var model: BrowserShortcutSettingsModel
    let isNarrow: Bool
    let requestReset: () -> Void

    // MARK: - Actions - Drawing

    var body: some View {
        let layout =
            isNarrow
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: CrestSpacing.small))
            : AnyLayout(HStackLayout(spacing: CrestSpacing.small))
        layout {
            // One takes the other's place, and both are as tall.
            if let search = model.keySearch {
                BrowserShortcutKeySearchField(model: model, search: search)
            } else {
                CrestSearchField(
                    LocalizedStringKey(SettingsLabel.searchShortcuts.text.key), text: $model.searchText
                )
                .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.search)
            }

            HStack(spacing: CrestSpacing.small) {
                Button(action: model.toggleKeySearch) {
                    Label(SettingsLabel.findByKeys.text, systemImage: "keyboard")
                }
                .buttonStyle(
                    CrestChromeButtonStyle(
                        controlSize: BrowserShortcutSettingsMetrics.findByKeysSize,
                        showsRestingFill: model.keySearch == nil, isSelected: model.keySearch != nil,
                        tint: model.keySearch == nil ? nil : CrestBrandTheme.accentText)
                )
                .help(Text(SettingsLabel.findByKeysHelp.text))
                .accessibilityAddTraits(model.keySearch == nil ? [] : .isSelected)
                .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.findByKeys)

                Button(action: requestReset) {
                    Text(SettingsLabel.resetAllEllipsis.text)
                        .padding(.horizontal, CrestSpacing.medium)
                        .frame(height: BrowserShortcutSettingsMetrics.findByKeysSize.height)
                }
                .buttonStyle(CrestChromeButtonStyle(controlSize: nil, showsRestingFill: true))
                .disabled(!model.hasCustomizations)
                .fixedSize()
                .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.resetAll)
            }
        }
    }
}

/// Stands where the search field does while the person looks for a
/// combination: it waits for the keys, shows them, and takes the next ones in
/// their place, so none of them runs an action. Once the keyboard went to
/// something else, pressing it waits again.
private struct BrowserShortcutKeySearchField: View {
    // MARK: - Variables

    let model: BrowserShortcutSettingsModel
    let search: BrowserShortcutKeySearch

    // MARK: - Actions - Drawing

    var body: some View {
        HStack(spacing: CrestSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if let holders = search.holders {
                CrestKeyCaps(caps: holders.caps)
            } else {
                Text(SettingsLabel.pressKeysToFind.text)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: model.toggleKeySearch) {
                Label(SettingsLabel.clearSearch.text, systemImage: "xmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(CrestChromeButtonStyle.circle(diameter: CrestFieldMetrics.clearControlDiameter))
        }
        .background {
            if search.isWaiting {
                BrowserShortcutKeyCatcher(
                    receive: { shortcut in shortcut.map(model.search) },
                    clear: nil,
                    end: model.endKeySearch)
            }
        }
        .crestFieldSurface(isFocused: search.isWaiting, minHeight: CrestFieldMetrics.pointerSearchHeight)
        .contentShape(.rect)
        .onTapGesture(perform: model.resumeKeySearch)
    }
}
