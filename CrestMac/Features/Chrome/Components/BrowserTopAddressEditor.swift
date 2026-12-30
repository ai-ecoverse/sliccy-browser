import AppKit
import SwiftUI

/// The summary measures the resting domain. During the short move only
/// glyphs travel. The native editor takes focus in its final frame so the
/// field editor never scrolls a moving selection into view.
struct BrowserTopAddressEditor<Summary: View>: View {
    // MARK: - Variables

    let edit: BrowserAddressEdit
    let address: String
    let domain: String
    let domainFrame: CGRect
    let stacked: Bool
    @ViewBuilder let summary: (_ hidesDomain: Bool) -> Summary

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var progress: CGFloat = 0
    @State private var moving: String?
    @State private var generation = 0
    @State private var active: BrowserCommandPaletteModel?

    // MARK: - Actions - Presentation

    var body: some View {
        let palette = edit.isClosing ? nil : edit.model
        let flight = BrowserAddressFlight(
            text: moving, domain: domain, frame: domainFrame, original: address, stacked: stacked, progress: progress)
        summary(flight.matches)
            .modifier(flight)
            .clipped()
            .opacity(palette != nil && !edit.isOpening ? 0 : 1)
            .allowsHitTesting(edit.model == nil)
            .accessibilityHidden(palette != nil)
            .overlay(alignment: .leading) {
                if let palette {
                    BrowserCommandPaletteSearchField(
                        model: palette, presentation: .droppingFromBar, queryIsFocused: $focused
                    )
                    .id(ObjectIdentifier(palette))
                    .transition(.identity)
                    .opacity(edit.isOpening ? 0 : 1)
                    .allowsHitTesting(!edit.isOpening)
                }
            }
            .onChange(of: edit.isOpening) { _, opening in
                if !opening, palette != nil { moving = nil }
            }
            .onChange(of: palette.map(ObjectIdentifier.init), initial: true) { _, _ in
                update(palette)
            }
            // The page can move on by itself while its address is open.
            .onChange(of: address) { _, address in palette?.followAddress(address) }
    }

    // MARK: - Mutators

    private func update(_ palette: BrowserCommandPaletteModel?) {
        generation += 1
        let revision = generation
        let previous = active
        active = palette
        let opening = palette != nil
        let target: CGFloat = opening ? 1 : 0
        let animate = opening ? edit.isOpening : edit.surfaceAnimation(reduceMotion: reduceMotion) != nil
        let cancelled = previous?.openedWith == address && previous?.isCompletionSourceAvailable == true
        guard animate, opening || cancelled, let text = palette?.openedWith ?? previous?.query, !domainFrame.isEmpty
        else {
            progress = target
            moving = nil
            if let palette { edit.finishOpening(palette) }
            return
        }
        moving = text
        withAnimation(edit.textAnimation, completionCriteria: .logicallyComplete) {
            progress = target
        } completion: {
            guard generation == revision else { return }
            moving = nil
            if let palette { edit.finishOpening(palette) }
        }
    }

}
