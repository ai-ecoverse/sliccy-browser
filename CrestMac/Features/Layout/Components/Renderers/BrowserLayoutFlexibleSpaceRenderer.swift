import SwiftUI

/// Room that holds nothing and moves the window, as the title bar's empty
/// parts do. The editor draws a placeholder where it stands.
struct BrowserLayoutFlexibleSpaceRenderer: BrowserLayoutComponentRenderer {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    // MARK: - Actions - Presentation

    var body: some View {
        if slot.context.isInEditor {
            BrowserLayoutPiecePlaceholder(kind: slot.piece.kind, form: slot.form)
        } else {
            flexibleSpace
        }
    }

    /// Room that moves the window, as the title bar's empty parts do.
    private var flexibleSpace: some View {
        let form = slot.form
        return Color.clear
            .frame(minWidth: form.isAcross ? 0 : nil, maxWidth: form.isAcross ? .infinity : nil)
            .frame(minHeight: form.isAcross ? nil : 8, maxHeight: form.isAcross ? nil : .infinity)
            .background { BrowserLayoutChromeSurface(isInEditor: slot.context.isInEditor) }
            .accessibilityHidden(true)
    }

    // MARK: - Actions - Outside a Piece

    /// A gap in the row.
    static func rowMark() -> some View {
        Spacer(minLength: 2)
    }

    /// A dot in the middle of the side.
    static func columnMark() -> some View {
        BrowserLayoutDiagramDot().frame(maxWidth: .infinity)
    }
}
