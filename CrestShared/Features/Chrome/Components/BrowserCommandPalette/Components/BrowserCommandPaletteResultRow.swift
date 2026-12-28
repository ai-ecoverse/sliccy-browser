import SwiftUI

struct BrowserCommandPaletteResultRow: View, Equatable {
    let model: BrowserCommandPaletteModel
    let item: BrowserCommandPaletteItem
    var isSelected = false
    var selectedOpening: PaletteOpening = .here
    /// The row names its kind at its end, as the blended layout shows it.
    var namesKind = false

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model
            && lhs.item == rhs.item
            && lhs.isSelected == rhs.isSelected
            && lhs.selectedOpening == rhs.selectedOpening
            && lhs.namesKind == rhs.namesKind
    }

    var body: some View {
        Button {
            model.activate(item)
        } label: {
            HStack(spacing: CrestSpacing.medium) {
                BrowserCommandPaletteRowIcon(model: model, row: item.row)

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
                    model: model,
                    row: item.row,
                    isSelected: isSelected,
                    selectedOpening: selectedOpening,
                    namesKind: namesKind
                )

                Image(systemName: isSelected ? selectedOpening.symbol : "arrow.forward")
                    .foregroundStyle(.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .buttonStyle(
            BrowserCommandPaletteRowButtonStyle(
                isSelected: isSelected, accent: model.selectionAccent
            )
        )
        .accessibilityValue(model.engineBadge(for: item.row).map { Text($0.pageDescription) } ?? Text(verbatim: ""))
        .accessibilityHint(item.row.reason.map { Text($0.text) } ?? Text(verbatim: ""))
        .accessibilityIdentifier("command-palette-result-\(item.index)")
        .browserCommandPaletteHoverSelection(model: model, index: item.index)
    }
}

#if DEBUG
    #Preview("Tab and command results") {
        let model = BrowserCommandPalettePreviewFixture.model(query: "swift")
        VStack(spacing: 4) {
            BrowserCommandPaletteResultRow(model: model, item: BrowserCommandPalettePreviewFixture.tabItem)
            BrowserCommandPaletteResultRow(model: model, item: BrowserCommandPalettePreviewFixture.commandItem)
        }.padding().frame(width: 600)
    }
#endif
