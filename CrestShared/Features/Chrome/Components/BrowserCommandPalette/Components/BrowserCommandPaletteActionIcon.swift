import SwiftUI

/// The same glyph appears in the selected row and in the active address field.
struct BrowserCommandPaletteActionIcon: View {
    // MARK: - Variables

    let model: BrowserCommandPaletteModel
    let row: PaletteRow
    let size: CGFloat
    var isProminent = false

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if let tab = model.tab(for: row) {
                TabStateFaviconView(
                    tab: tab,
                    favicons: model.browser.core.state.favicons,
                    profileID: model.space?.profileID,
                    size: size
                )
                .overlay(alignment: .bottomTrailing) {
                    TabEngineBadge(
                        tabID: tab.id,
                        scale: size / TabFaviconMetrics.defaultSize)
                }
            } else if let provider = model.searchProvider(for: row) {
                BrowserSearchProviderIcon(
                    provider: provider,
                    profileID: model.space?.profileID,
                    size: size
                )
            } else if !isProminent, let icon = model.siteIcon(for: row) {
                BrowserCommandPaletteSiteIcon(icon: icon, badge: row.symbol, size: size) { symbol }
            } else {
                symbol
            }
        }
    }

    /// The row's own symbol, which it wears when nothing else stands for it.
    private var symbol: some View {
        Image(systemName: row.symbol)
            .font(
                .system(
                    size: BrowserCommandPaletteMetrics.rowSymbolPointSize,
                    weight: .semibold
                )
            )
            .foregroundStyle(.secondary)
    }
}
