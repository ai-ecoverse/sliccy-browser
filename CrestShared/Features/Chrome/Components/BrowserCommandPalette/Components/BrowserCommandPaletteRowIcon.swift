import SwiftUI

struct BrowserCommandPaletteRowIcon: View {
    // MARK: - Variables

    let model: BrowserCommandPaletteModel
    let row: PaletteRow

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserCommandPaletteActionIcon(model: model, row: row, size: BrowserCommandPaletteMetrics.rowFaviconSize)
            .frame(
                width: BrowserCommandPaletteMetrics.rowIconContainerSize,
                height: BrowserCommandPaletteMetrics.rowIconContainerSize
            )
            .background(
                .primary.opacity(BrowserCommandPaletteMetrics.rowIconBackgroundOpacity),
                in: .rect(cornerRadius: CrestRadius.compact)
            )
    }
}

#if DEBUG
    #Preview("Result icons") {
        let model = BrowserCommandPalettePreviewFixture.model(query: "swift")
        HStack(spacing: 20) {
            BrowserCommandPaletteRowIcon(model: model, row: BrowserCommandPalettePreviewFixture.intentRow)
            BrowserCommandPaletteRowIcon(model: model, row: BrowserCommandPalettePreviewFixture.tabRow)
            BrowserCommandPaletteRowIcon(model: model, row: BrowserCommandPalettePreviewFixture.commandRow)
        }.padding()
    }
#endif
