import SwiftUI

/// The window's own buttons: the cells they stand in, where AppKit draws
/// them, and in the editor the picture it draws of them.
struct BrowserLayoutWindowButtonsRenderer: BrowserLayoutComponentRenderer {
    // MARK: - Static Variables

    /// Where the window's own buttons stand in AppKit's title bar: their
    /// first one's distance from the window's edge, and their centre's
    /// height.
    private static let nativeWindowButtons = (inset: BrowserLayoutPlan.windowButtonsStart, centerY: CGFloat(26))

    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    // MARK: - Actions - Presentation

    /// The window's buttons, which the editor draws for itself, and a page
    /// beside the shown one too, as the window has only the one set.
    var body: some View {
        if slot.context.isInEditor || slot.context.isBeside {
            BrowserLayoutWindowButtonsGlyph()
        } else {
            windowButtonsRoom
        }
    }

    /// The cells the window's own buttons stand in. They are AppKit's, so a
    /// marker tells the window where to put them: as far along and down from
    /// their own place as centres them in the cells.
    private var windowButtonsRoom: some View {
        Color.clear
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    let reach = Self.windowButtonsReach(in: proxy.size)
                    BrowserWindowControlsAnchorMarker(anchor: slot.context.windowControls)
                        .frame(width: reach.width, height: 1)
                        // The buttons stay where they are while the sidebar
                        // shakes against its floor.
                        .modifier(CrestBoundaryShakeStill())
                        .padding(.leading, reach.minX)
                        .padding(.top, reach.minY)
                        .allowsHitTesting(false)
                }
            }
            .background { BrowserWindowTitleBarSurface() }
            .accessibilityHidden(true)
    }

    /// The marker's span in the room of `size` the buttons take: AppKit's
    /// place for them, moved so they stand where the room puts its columns,
    /// as far in from its start as AppKit's are from the window's edge
    /// past a side's inset, centred down it. A marker at the room's start
    /// and the window's top leaves them where AppKit puts them.
    static func windowButtonsReach(in size: CGSize) -> CGRect {
        let native = nativeWindowButtons
        let along = -BrowserLayoutGrid.inset
        return CGRect(x: along, y: size.height / 2 - native.centerY, width: size.width - along, height: 1)
    }

    // MARK: - Actions - Outside a Piece

    /// The buttons' room in a row of a preset's picture, which the picture's
    /// own lights draw over.
    static func rowMark() -> some View {
        Color.clear.frame(width: 12, height: BrowserLayoutDiagramDot.stroke)
    }
}
