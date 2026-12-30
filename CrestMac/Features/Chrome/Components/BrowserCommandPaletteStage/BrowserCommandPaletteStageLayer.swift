import AppKit
import SwiftUI

/// A window's command palette over the window, on a native stage that Core
/// Animation moves: the scrim or the space a click closes it from, and the
/// palette's card, which fades in as it drops the last few points into place
/// and leaves the way it came. SwiftUI lays the palette out once; its motion
/// plays on the stage's layers at the display's full rate.
///
/// The stage stays in the window while a palette shows or leaves, and goes
/// once it has left, so nothing of it lies over the window otherwise.
struct BrowserCommandPaletteStageLayer<Palette: View>: View {
    // MARK: - Types

    /// Reaches the stage's native view from the palette's own dismissal, so
    /// the palette starts to leave before the window is drawn again without
    /// it.
    @MainActor
    final class Handle {
        weak var view: BrowserCommandPaletteStageView<Palette>?
    }

    // MARK: - Variables

    /// What the palette was opened for, while one shows.
    let mode: BrowserCommandPaletteMode?
    /// Whether a scrim dims the window behind the palette, as it does behind
    /// one centered over the window; one grown out of an address field has
    /// none.
    let dimsWindow: Bool
    /// Whether the card comes up into place from below, as one over a field
    /// at the window's bottom does, rather than down from above.
    var comesFromBelow = false
    let dismiss: () -> Void
    /// The palette opened for a mode, given how it closes: through the stage
    /// first.
    let palette: (BrowserCommandPaletteMode, _ dismiss: @escaping () -> Void) -> Palette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Whether the stage holds a palette that shows or is leaving.
    @State private var isUp = false
    @State private var handle = Handle()

    // MARK: - Actions - Presentation

    var body: some View {
        let isShown = mode != nil
        ZStack {
            if isShown || isUp {
                BrowserCommandPaletteStage(
                    palette: mode.map { palette($0, closeThroughStage) },
                    handle: handle,
                    scrim: dimsWindow ? scrim : nil,
                    comesFromBelow: comesFromBelow,
                    spring: BrowserCommandSurfaceMorph.commandPaletteSpring(reduceMotion: reduceMotion),
                    dismiss: closeThroughStage,
                    didLeave: { isUp = false }
                )
            }
        }
        .onChange(of: isShown, initial: true) { _, isShown in
            if isShown { isUp = true }
        }
    }

    /// Closes the palette, starting its departure on the stage first.
    private var closeThroughStage: () -> Void {
        { [handle, dismiss] in
            handle.view?.leaveAtOnce()
            dismiss()
        }
    }

    /// The scrim's color behind a palette centered over the window.
    private var scrim: NSColor {
        NSColor.black.withAlphaComponent(
            BrowserCommandPaletteMetrics.scrimOpacity.scrimOpacity(reduceTransparency: reduceTransparency))
    }
}
