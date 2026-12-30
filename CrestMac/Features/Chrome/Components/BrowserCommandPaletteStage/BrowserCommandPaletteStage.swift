import AppKit
import SwiftUI

/// The command palette's stage in a window's SwiftUI tree, which hands the
/// palette to its native view (``BrowserCommandPaletteStageLayer``).
struct BrowserCommandPaletteStage<Palette: View>: NSViewRepresentable {
    // MARK: - Variables

    let palette: Palette?
    let handle: BrowserCommandPaletteStageLayer<Palette>.Handle
    let scrim: NSColor?
    let comesFromBelow: Bool
    let spring: Spring?
    let dismiss: () -> Void
    /// Told once the palette has left.
    let didLeave: () -> Void

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> BrowserCommandPaletteStageView<Palette> {
        let view = BrowserCommandPaletteStageView<Palette>()
        handle.view = view
        return view
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView: BrowserCommandPaletteStageView<Palette>, context: Context
    ) -> CGSize? {
        // The window gives the stage all of itself; nothing inside is measured.
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }

    func updateNSView(_ view: BrowserCommandPaletteStageView<Palette>, context: Context) {
        view.dismiss = dismiss
        view.didLeave = didLeave
        view.show(palette, scrim: scrim, fromBelow: comesFromBelow, along: spring)
    }

    static func dismantleNSView(_ view: BrowserCommandPaletteStageView<Palette>, coordinator: ()) {
        view.stop()
    }
}
