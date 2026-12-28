import SwiftUI

/// The Extensions button's list: every extension the shown Space has, on the
/// button's own plate (``BrowserLayoutGrownPlate``), whose header keeps the
/// button lit where it stands.
struct BrowserLayoutExtensionsList: View {
    // MARK: - Variables

    let context: BrowserLayoutPieceContext
    let presentation: BrowserLayoutPlatePresentation
    let region: BrowserLayoutListRegion

    private var browser: BrowserStore { context.model.browser }

    // MARK: - Actions - Presentation

    var body: some View {
        if let shown = browser.shownSpace {
            let page = context.page(shownIn: shown)
            let query = OpenExtensionsList(
                facts: region.facts,
                contentHeight: Double(BrowserEngineExtensionsList.height(of: shown, page: page, browser: browser)))
            if let list = try? browser.core.query(query) {
                BrowserLayoutGrownPlate(presentation: presentation, region: region, list: list.plate, browser: browser)
                {
                    header(list)
                } rows: { showsRows in
                    BrowserEngineExtensionsList(
                        space: shown, page: page, browser: browser, control: presentation.controlFrame,
                        growsUp: list.plate.growsUp, showsRows: showsRows, close: presentation.close(then:))
                }
                // A Space that locks keeps its extensions to itself.
                .onChange(of: context.isSpaceLocked, initial: true) { _, isLocked in
                    if isLocked { presentation.dismiss() }
                }
            }
        }
    }

    /// The button's row: the list's title clear of the button, and the button
    /// lit where it stands, which closes the list.
    private func header(_ list: LayoutExtensionsListPlacement) -> some View {
        Button(action: presentation.close) {
            ZStack(alignment: .leading) {
                Text(BrowserCommand.listExtensions.title)
                    .font(CrestTypography.label.weight(.semibold))
                    .lineLimit(1)
                    .frame(width: CGFloat(list.titleWidth), alignment: .leading)
                    .offset(x: CGFloat(list.titleX))
                if !region.form.isRail {
                    // Over the button itself, which the plate covers.
                    Image(systemName: BrowserCommand.listExtensions.symbol)
                        .frame(width: region.control.width, height: region.control.height)
                        .background {
                            RoundedRectangle(cornerRadius: CrestRadius.compact, style: .continuous)
                                .fill(CrestColor.selection)
                        }
                        .offset(x: region.control.minX - list.plate.frame.rect.minX)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
