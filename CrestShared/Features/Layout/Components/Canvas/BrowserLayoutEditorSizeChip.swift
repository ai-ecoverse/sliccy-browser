import SwiftUI

/// The chip beside the piece the pointer rests on in the layout editor: the
/// piece's size in grid cells, which its grabbers snap between (down a wide
/// side, its columns by its rows), and Grow,
/// which a press turns on and off. Paper in either appearance, as the
/// editor's badges are, so it reads on a Space's colours and on the page
/// alike. The canvas takes the presses on it.
struct BrowserLayoutEditorSizeChip: View {
    // MARK: - Static Variables

    /// The chip's own coordinates, where Grow is measured.
    private static let space = "BrowserLayoutEditorSizeChip"

    // MARK: - Variables

    /// The cells the piece takes along its run, shown while it doesn't grow.
    let units: Int?
    /// The columns the piece takes across a wide side, where it may take
    /// fewer than the side's.
    let columns: Int?
    /// Whether the piece may grow where it stands, and whether it does.
    let canGrow: Bool
    let grows: Bool
    /// Whether the piece grows across its row rather than down its column.
    let isAcross: Bool
    /// Whether the pointer rests on Grow.
    let isGrowHovered: Bool
    /// Whether its grabber is pushed past where the piece stops, which turns
    /// its count red, as the grabber is.
    let isAtLimit: Bool
    /// Where Grow stands in the chip, for the canvas to take its presses.
    let placesGrow: (CGRect) -> Void

    private var showsUnits: Bool {
        units != nil && !(canGrow && grows)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        HStack(spacing: 0) {
            count
                .monospacedDigit()
                .padding(.horizontal, 8)
                .foregroundStyle(isAtLimit ? BrowserLayoutEditorGrabber.limit : CrestBrandPalette.ink)
            if showsUnits || columns != nil, canGrow {
                Rectangle()
                    .fill(CrestBrandPalette.ink.opacity(0.12))
                    .frame(width: CrestLayout.hairline, height: BrowserLayoutEditorReadout.height - 8)
            }
            if canGrow {
                grow
            }
        }
        .modifier(BrowserLayoutEditorReadout(inset: 0))
        .coordinateSpace(.named(Self.space))
    }

    /// The cells the piece takes: down a wide side its columns by its rows,
    /// along a row its columns and down a rail its rows, as the settings
    /// column counts them, or its columns where it grows.
    @ViewBuilder
    private var count: some View {
        if showsUnits, let units, let columns {
            Text("\(columns) × \(units)")
        } else if showsUnits, let units {
            Text(isAcross ? "^[\(units) column](inflect: true)" : "^[\(units) row](inflect: true)")
        } else if let columns {
            Text("^[\(columns) column](inflect: true)")
        }
    }

    private var grow: some View {
        HStack(spacing: 4) {
            Image(systemName: isAcross ? "arrow.left.and.right" : "arrow.up.and.down")
                .font(.system(size: 9, weight: .heavy))
            Text("Grow")
        }
        .foregroundStyle(grows ? CrestBrandPalette.paper : CrestBrandPalette.ink)
        .padding(.horizontal, 8)
        .frame(height: BrowserLayoutEditorReadout.height - 4)
        .background {
            Capsule()
                .fill(
                    grows
                        ? CrestBrandPalette.crestBlue
                        : CrestBrandPalette.ink.opacity(isGrowHovered ? 0.08 : 0))
        }
        .padding(.horizontal, 2)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.space))
        } action: {
            placesGrow($0)
        }
    }
}
