import SwiftUI

/// The closed iPhone Duo's column while the bar's editor is open. The system
/// draws its toolbar and takes every touch on it, so nothing could be picked up
/// there; Crest draws the buttons itself in the same place instead, over the
/// room the toolbar leaves.
struct MobileBarEditorColumn: View {
    // MARK: - Static Variables

    private static let restingOpacity = 0.4

    // MARK: - Variables

    let bar: MobileBarModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        if let stage = bar.editing.stage, let shown = bar.shown, (bar.facts?.columnRoom ?? 0) > 0 {
            GeometryReader { proxy in
                let strip = stage.columnStrip
                let origin = proxy.frame(in: .global).origin
                let isOnRight = strip.midX > stage.frame.midX
                ZStack(alignment: isOnRight ? .topLeading : .topTrailing) {
                    Color.clear
                        .contentShape(.rect)
                        .modifier(MobileBarTouches(bar: bar, stage: stage))
                        .accessibilityHidden(true)
                    buttons(shown, isOnRight: isOnRight)
                        .padding(.top, MobileSystemColumn.closedTop)
                        .padding(isOnRight ? .leading : .trailing, MobileSystemColumn.pageInset)
                        .allowsHitTesting(false)
                }
                .frame(width: strip.width, height: strip.height)
                .position(x: strip.midX - origin.x, y: strip.midY - origin.y)
            }
            // The stage counts from the left, whichever way the language reads.
            .environment(\.layoutDirection, .leftToRight)
            .ignoresSafeArea()
        }
    }

    /// The buttons stand over their glass and not in it, in one list, so one
    /// that changes its glass only moves.
    private func buttons(_ shown: BarFitted, isOnRight: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(shown.column, id: \.self) { piece in
                glyph(piece.symbol)
                    .modifier(MobileBarPieceEditing(piece: piece, bar: bar, place: .column))
                    .padding(.top, gap(above: piece, in: shown))
            }
            // The dock button is the toolbar's own, and stays.
            glyph(isOnRight ? "sidebar.right" : "sidebar.left")
                .opacity(Self.restingOpacity)
                .accessibilityHidden(true)
                .padding(.top, shown.column.isEmpty ? 0 : MobileSystemColumn.groupGap)
        }
        .background(alignment: .top) {
            VStack(spacing: MobileSystemColumn.groupGap) {
                // A piece of glass goes with its last button, so one that joins
                // from above makes it longer.
                ForEach(shown.columnGroups, id: \.last) { glass(holding: $0.count) }
                glass(holding: 1)
            }
        }
        .animation(CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: shown)
    }

    private func glass(holding count: Int) -> some View {
        Color.clear
            .frame(width: MobileSystemColumn.button, height: MobileSystemColumn.length(of: count))
            .crestGlass(in: .capsule)
    }

    private func gap(above piece: BarPiece, in shown: BarFitted) -> CGFloat {
        guard piece != shown.column.first else { return 0 }
        return shown.columnStarts.contains(piece) ? MobileSystemColumn.groupGap : MobileSystemColumn.buttonGap
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: MobileSystemColumn.glyph))
            .frame(width: MobileSystemColumn.button, height: MobileSystemColumn.button)
    }
}
