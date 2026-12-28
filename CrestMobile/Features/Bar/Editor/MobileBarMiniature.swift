import SwiftUI

/// A small drawing of a bar over a page: a box for each run of buttons, a
/// lighter one for the address, and the closed iPhone Duo's column.
struct MobileBarMiniature: View {
    // MARK: - Static Variables

    static let size = CGSize(width: 74, height: 56)
    /// How wide the whole bar draws, and how far apart its boxes stand.
    private static let barWidth: CGFloat = 66
    private static let gap: CGFloat = 2
    private static let boxHeight: CGFloat = 9
    private static let boxOutline: CGFloat = 0.75
    private static let buttonsOpacity = 0.9
    private static let addressOpacity = 0.38
    /// How far the bar stands from the page's edge, and the column from its
    /// own.
    private static let bottomRoom: CGFloat = 5
    private static let topRoom: CGFloat = 13
    private static let columnRoom = CGSize(width: 5, height: 4)
    private static let columnWidth: CGFloat = 8
    /// What each button more adds to a box that isn't to scale.
    private static let buttonStep: CGFloat = 4
    /// The page's heading and the picture under it.
    private static let headingHeight: CGFloat = 9
    private static let pictureHeight: CGFloat = 18
    private static let pictureOpacity = 0.4

    // MARK: - Variables

    let fitted: BarFitted
    /// The screen the bar was fitted to.
    let facts: BarFacts

    private var showsColumn: Bool { facts.columnRoom > 0 && !fitted.column.isEmpty }
    private var standsAtTop: Bool { fitted.edge == .top }

    // MARK: - Actions - Drawing

    var body: some View {
        page
            .overlay(alignment: standsAtTop ? .top : .bottom) {
                row
                    // A bar at the top stops short of the column beside it.
                    .padding(.trailing, standsAtTop && showsColumn ? Self.columnWidth + Self.gap : 0)
                    .frame(width: Self.barWidth)
                    .padding(standsAtTop ? .top : .bottom, standsAtTop ? Self.topRoom : Self.bottomRoom)
            }
            .overlay(alignment: .topTrailing) {
                if showsColumn {
                    box(opacity: Self.buttonsOpacity)
                        .frame(
                            width: Self.columnWidth,
                            height: Self.boxHeight + Self.buttonStep * CGFloat(fitted.column.count)
                        )
                        .padding(.trailing, Self.columnRoom.width)
                        .padding(.top, Self.columnRoom.height)
                }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .clipShape(.rect(cornerRadius: CrestSelectableCardDensity.miniature.cornerRadius ?? 0, style: .continuous))
            .accessibilityHidden(true)
    }

    private var page: some View {
        VStack(spacing: 0) {
            CrestBrandTheme.action.frame(height: Self.headingHeight)
            CrestBrandPalette.butter.opacity(Self.pictureOpacity).frame(height: Self.pictureHeight)
            Spacer(minLength: 0)
        }
        .background(CrestBrandTheme.surface)
    }

    private var row: some View {
        HStack(spacing: Self.gap) {
            run(of: fitted.before)
            box(opacity: Self.addressOpacity).frame(height: Self.boxHeight)
            run(of: fitted.after)
        }
    }

    @ViewBuilder
    private func run(of pieces: [BarPiece]) -> some View {
        if !pieces.isEmpty {
            let width = CrestLayout.glassIconButtonDiameter * CGFloat(pieces.count)
            // In a wide row a button to scale would only be a sliver.
            let least = Self.boxHeight + Self.buttonStep * CGFloat(pieces.count - 1)
            box(opacity: Self.buttonsOpacity)
                .frame(width: max(least, width * Self.barWidth / CGFloat(facts.rowWidth)), height: Self.boxHeight)
        }
    }

    private func box(opacity: Double) -> some View {
        Capsule()
            .fill(CrestBrandTheme.action)
            .opacity(opacity)
            .background { Capsule().inset(by: -Self.boxOutline).fill(CrestBrandTheme.surface) }
    }
}
