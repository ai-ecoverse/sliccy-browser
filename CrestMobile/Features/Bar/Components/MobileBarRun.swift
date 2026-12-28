import SwiftUI

/// Buttons of the bar that stand side by side on one piece of glass: a circle
/// for one, a capsule for more.
struct MobileBarRun: View {
    // MARK: - Variables

    let pieces: [BarPiece]
    let context: MobileBarContext

    var body: some View {
        CrestGlassGroup(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(pieces, id: \.self) { piece in
                    if piece != pieces.first {
                        Divider()
                            .frame(height: MobileBrowserChromeLayout.barDividerHeight)
                            .opacity(MobileBrowserChromeLayout.barDividerOpacity)
                    }
                    MobileBarPieceView(piece: piece, context: context, place: .row)
                        .modifier(MobileBarPieceEditing(piece: piece, bar: context.bar))
                }
            }
            .padding(.horizontal, pieces.count > 1 ? MobileBrowserChromeLayout.barRunHorizontalPadding : 0)
            .crestInteractiveGlass(in: .capsule)
        }
    }
}
