import SwiftUI

/// The button that opens Site Controls for the page the window shows.
struct MobileLayoutSiteControlsButton: View {
    // MARK: - Static Variables

    private static let symbol = "ellipsis.circle"

    // MARK: - Variables

    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext
    var size = MobileLayoutButtonLook.size

    var body: some View {
        if form == .menu {
            MobileLayoutButton(command: .showSiteControls, symbol: Self.symbol, form: form, context: context)
        } else if let pages = context.pageActions, pages.isAvailable {
            MobilePageActionsMenu(
                browser: context.browser, pages: pages, systemImage: Self.symbol, controlSize: size,
                isToolbarItem: form == .column
            )
            .font(CrestTypography.touchControlGlyph)
        } else {
            Button("Page Actions", systemImage: Self.symbol) {}
                .modifier(MobileLayoutButtonLook(form: form))
                .disabled(!context.isArranging)
        }
    }
}
