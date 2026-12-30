import SwiftUI

/// The shortcuts a search found, in a card for each section.
struct BrowserShortcutList: View {
    // MARK: - Variables

    let model: BrowserShortcutSettingsModel
    let isNarrow: Bool

    @Environment(\.browserSettingsTabState) private var tabState
    @State private var standaloneScroll = BrowserNativeScrollState()

    // MARK: - Actions - Drawing

    var body: some View {
        let groups = model.groups
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CrestSpacing.large) {
                ForEach(groups) { group in
                    BrowserShortcutCard(group: group, isNarrow: isNarrow, model: model)
                }
            }
        }
        .browserNativeScrollState(tabState?.scroll(for: .shortcuts) ?? standaloneScroll)
        .scrollContentBackground(.hidden)
        .overlay {
            if groups.isEmpty { empty }
        }
        .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.list)
    }

    @ViewBuilder
    private var empty: some View {
        if model.keySearch != nil {
            ContentUnavailableView(
                String(localized: SettingsLabel.noActionUsesKeys.text), systemImage: "keyboard")
        } else if model.searchText.isEmpty {
            ContentUnavailableView(String(localized: model.filter.emptyTitle), systemImage: "keyboard")
        } else {
            ContentUnavailableView.search(text: model.searchText)
        }
    }
}

/// A section's title over a card of its rows.
private struct BrowserShortcutCard: View {
    // MARK: - Variables

    let group: BrowserShortcutGroup
    let isNarrow: Bool
    let model: BrowserShortcutSettingsModel

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.small) {
            Text(group.title)
                .font(CrestTypography.sectionHeading)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, CrestSpacing.medium)

            VStack(spacing: 0) {
                ForEach(group.rows) { row in
                    if row.id != group.rows.first?.id {
                        Divider()
                            .padding(.leading, BrowserShortcutSettingsMetrics.dividerInset)
                    }
                    BrowserShortcutRowView(
                        row: row,
                        recording: model.recording.flatMap { $0.rowID == row.id ? $0 : nil },
                        question: model.question.flatMap { $0.request.rowID == row.id ? $0 : nil },
                        isNarrow: isNarrow,
                        model: model
                    )
                    .equatable()
                }
            }
            .background(CrestBrandTheme.surface, in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline)
                    .allowsHitTesting(false)
            }
        }
    }

    private static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CrestRadius.control, style: .continuous)
    }
}
