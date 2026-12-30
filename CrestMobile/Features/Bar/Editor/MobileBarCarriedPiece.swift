import SwiftUI

/// A piece of the bar while a finger carries it: larger, on a plate of its own
/// and off the screen. It turns back into the piece as it settles.
struct MobileBarCarriedPiece: View {
    // MARK: - Static Variables

    /// A button's plate, and how much larger it draws. The address is wide, so
    /// it grows only a little.
    private static let plateSize = CGSize(width: 46, height: 46)
    private static let plateRadius: CGFloat = 14
    private static let plateOpacity = 0.96
    private static let buttonScale: CGFloat = 1.16
    private static let addressScale: CGFloat = 1.03

    // MARK: - Variables

    let carry: MobileBarEditing.Carry
    /// The room the piece has where it is now.
    let size: CGSize
    let siteName: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasLeft = false

    private var isAddress: Bool { carry.piece == .address }
    private var isLifted: Bool { hasLeft && !carry.isSettling }

    private var scale: CGFloat {
        guard isLifted, !reduceMotion else { return 1 }
        return isAddress ? Self.addressScale : Self.buttonScale
    }

    private var plate: RoundedRectangle {
        RoundedRectangle(cornerRadius: isAddress ? size.height / 2 : Self.plateRadius, style: .continuous)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        content
            .frame(
                width: isLifted && !isAddress ? Self.plateSize.width : size.width,
                height: isLifted && !isAddress ? Self.plateSize.height : size.height
            )
            .background {
                plate
                    .fill(CrestBrandTheme.flyout.opacity(isLifted ? Self.plateOpacity : 0))
                    .crestElevation(isLifted ? .dragged : nil)
            }
            .scaleEffect(scale)
            .animation(CrestMotion.dragPreview.unlessReducingMotion(reduceMotion), value: isLifted)
            .onAppear { hasLeft = true }
    }

    @ViewBuilder private var content: some View {
        if isAddress {
            HStack(spacing: CrestSpacing.small) {
                glyph(carry.fitted.lead)
                Text(siteName ?? String(localized: carry.piece.title))
                    .font(.callout)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                glyph(carry.fitted.trail)
            }
            .padding(.horizontal, MobileCompactAddressBarLayout.horizontalPadding)
        } else {
            Image(systemName: carry.piece.symbol)
                .font(
                    carry.spot.place == .column
                        ? .system(size: MobileSystemColumn.glyph)
                        : .system(size: MobileBrowserChromeLayout.compactToolbarSymbolSize, weight: .semibold))
        }
    }

    /// A button the address takes along at one of its ends.
    @ViewBuilder
    private func glyph(_ piece: BarPiece?) -> some View {
        if let piece {
            Image(systemName: piece.symbol)
                .font(CrestTypography.compactControlGlyph)
                .foregroundStyle(.secondary)
        }
    }
}
