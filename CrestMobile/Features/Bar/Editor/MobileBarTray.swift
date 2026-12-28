import SwiftUI

/// What the bar leaves out, each piece with its name under it. A tap adds one,
/// and a drag carries it to where it goes.
struct MobileBarTray: View {
    // MARK: - Static Variables

    private static let plateSize: CGFloat = 44
    private static let plateRadius: CGFloat = 14
    /// The fewest pieces side by side, the most rows on a phone held upright,
    /// and the room a piece needs for its name.
    private static let fewestColumns = 6
    private static let rows = 2
    private static let pieceRoom: CGFloat = 62

    // MARK: - Variables

    let bar: MobileBarModel
    /// The room the pieces have side by side.
    let width: CGFloat

    private var pieces: [BarPiece] { bar.editing.unplaced(in: bar.shown) }

    /// Enough columns for two rows, and more where the screen is wide.
    private var columns: [GridItem] {
        let count = max(
            Self.fewestColumns, (pieces.count + Self.rows - 1) / Self.rows, Int(width / Self.pieceRoom))
        return Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: count)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        if !pieces.isEmpty {
            LazyVGrid(columns: columns, spacing: CrestSpacing.medium) {
                ForEach(pieces, id: \.self, content: item)
            }
        }
    }

    private func item(_ piece: BarPiece) -> some View {
        VStack(spacing: CrestSpacing.extraSmall) {
            Image(systemName: piece.symbol)
                .font(CrestTypography.touchControlGlyph)
                .frame(width: Self.plateSize, height: Self.plateSize)
                .background(CrestColor.chromeSurface, in: .rect(cornerRadius: Self.plateRadius, style: .continuous))
                .modifier(MobileBarSpotMark(spot: MobileBarSpot(.tray, piece), editing: bar.editing))
            Text(piece.title)
                .font(CrestTypography.compactMetadata.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .opacity(bar.editing.isCarrying(piece) ? 0 : 1)
        .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
        // The editor has the touches here, so VoiceOver gets the tap by name.
        .accessibilityElement()
        .accessibilityLabel(Text(piece.title))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Adds it to the bar")
        .accessibilityAction { bar.change(.addToBar(AddToBar(piece: piece))) }
        .accessibilityIdentifier("bar-tray-" + piece.name)
    }
}
