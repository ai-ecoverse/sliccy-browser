import SwiftUI

/// The way between Spaces side by side, where the row has room for every one
/// of them, or one button that lists them.
struct MobileLayoutSpaces: View {
    // MARK: - Static Variables

    /// The most Spaces a row shows side by side. More make one button, since
    /// a switcher this narrow would scroll.
    private static let mostSideBySide = 3
    /// What the switcher gives up of its own insets in the editor's well.
    private static let wellTrim =
        MobileLayoutSideLines.sharedWellInset - BrowserSpaceSwitcherLayout.scrollingTrackHorizontalInset

    // MARK: - Variables

    /// Whether the piece has a line of a side to itself, which the Spaces
    /// share the whole width of, and scroll along once they don't fit.
    let isLine: Bool
    /// Whether the Spaces spread over the room a row of a side leaves them,
    /// rather than stand as wide as they need.
    let fillsRow: Bool
    let name: MobileLayoutPieceSummary
    let context: MobileLayoutPieceContext

    @Environment(\.spacePagerPresentation) private var pager

    private var fullWidth: CGFloat { Self.fullWidth(in: context.browser) }

    var body: some View {
        if isLine {
            switcher
                .padding(.horizontal, context.isArranging ? Self.wellTrim : 0)
                // The switcher's room above it is shared with below, so it
                // stands in the middle of its line.
                .padding(.top, -BrowserSpaceSwitcherLayout.scrollingTrackTopInset / 2)
                .padding(.bottom, BrowserSpaceSwitcherLayout.scrollingTrackTopInset / 2)
        } else if fullWidth > MobileLayoutButtonLook.size.width {
            MobileLayoutFoldingPiece(fullWidth: fullWidth, fillsRow: fillsRow) {
                switcher
                    // The switcher's own insets hold it off a side's edges.
                    .padding(.horizontal, -BrowserSpaceSwitcherLayout.scrollingTrackHorizontalInset)
                    .padding(.top, -BrowserSpaceSwitcherLayout.scrollingTrackTopInset)
            } folded: {
                button
            }
        } else {
            button
        }
    }

    // MARK: - Actions - Reading

    /// The width that shows every Space of `browser`, each as wide as a
    /// finger, or a button's where there are too many for a row.
    static func fullWidth(in browser: BrowserStore) -> CGFloat {
        let count = browser.availableSpaces.count
        guard count <= mostSideBySide else { return MobileLayoutButtonLook.size.width }
        return CGFloat(max(1, count)) * MobileLayoutButtonLook.size.width
            + 2 * CrestSpaceIconPickerMetrics.trackPadding
    }

    // MARK: - Actions - Drawing

    private var switcher: some View {
        BrowserSpaceSwitcher(browser: context.browser, capabilities: context.capabilities) {
            context.go(to: $0, through: pager)
        }
    }

    private var button: some View {
        MobileLayoutSpacesMenu(name: name, context: context)
            .modifier(MobileLayoutButtonLook(form: .bar))
            .modifier(MobileLayoutRunGlass())
    }
}
