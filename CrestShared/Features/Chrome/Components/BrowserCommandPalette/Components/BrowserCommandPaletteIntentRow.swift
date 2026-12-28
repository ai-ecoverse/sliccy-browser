import SwiftUI

/// A row the palette leads with or runs as typed: the best match, the
/// address or search for the text, a search provider, a calculation or a pasted
/// address. It shows larger, and its end says where Return opens it.
struct BrowserCommandPaletteIntentRow: View, Equatable {
    let model: BrowserCommandPaletteModel
    let item: BrowserCommandPaletteItem
    var isSelected = false
    var selectedOpening: PaletteOpening = .here

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model
            && lhs.item == rhs.item
            && lhs.isSelected == rhs.isSelected
            && lhs.selectedOpening == rhs.selectedOpening
    }

    var body: some View {
        Button {
            model.activate(item)
        } label: {
            HStack(spacing: CrestSpacing.medium) {
                Group {
                    if model.tab(for: item.row) != nil {
                        BrowserCommandPaletteRowIcon(model: model, row: item.row)
                    } else if let provider = model.searchProvider(for: item.row) {
                        BrowserSearchProviderIcon(
                            provider: provider,
                            profileID: model.space?.profileID,
                            size: BrowserCommandPaletteMetrics.intentSymbolPointSize
                        )
                    } else {
                        Image(systemName: item.row.symbol)
                            .font(
                                .system(
                                    size: BrowserCommandPaletteMetrics.intentSymbolPointSize,
                                    weight: .semibold
                                )
                            )
                    }
                }
                .frame(
                    width: BrowserCommandPaletteMetrics.rowIconContainerSize,
                    height: BrowserCommandPaletteMetrics.rowIconContainerSize
                )
                .background(
                    .primary.opacity(
                        BrowserCommandPaletteMetrics.rowIconBackgroundOpacity
                    ),
                    in: .rect(
                        cornerRadius: CrestRadius.compact
                    )
                )
                .accessibilityHidden(true)

                VStack(
                    alignment: .leading,
                    spacing: CrestSpacing.extraExtraSmall
                ) {
                    Text(verbatim: item.row.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    BrowserCommandPaletteRowDetail(model: model, row: item.row)
                }

                Spacer(minLength: CrestSpacing.medium)

                BrowserCommandPaletteRowTrailing(
                    model: model, row: item.row, isSelected: isSelected, selectedOpening: selectedOpening)

                Image(systemName: isSelected ? selectedOpening.symbol : "arrow.turn.down.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .buttonStyle(
            BrowserCommandPaletteRowButtonStyle(
                isSelected: isSelected, accent: model.selectionAccent
            )
        )
        .accessibilityLabel(Text(verbatim: item.row.title))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityHint(item.row.reason.map { Text($0.text) } ?? Text(verbatim: ""))
        .accessibilityIdentifier("command-palette-primary-action")
        .browserCommandPaletteHoverSelection(model: model, index: item.index)
    }

    /// The row's second line and, for a command that has them, its keys,
    /// which the row's own label would otherwise leave out.
    private var spokenValue: String {
        [item.row.subtitle, model.keyCaps(for: item.row)?.spokenDescription() ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

#if DEBUG
    #Preview("Search intent") {
        BrowserCommandPaletteIntentRow(
            model: BrowserCommandPalettePreviewFixture.model(query: "swift"),
            item: BrowserCommandPalettePreviewFixture.intentItem
        )
        .padding().frame(width: 600)
    }
#endif
