import SwiftUI

/// The shown Space's pinned tabs as icons, side by side across a bar or down a
/// rail. They scroll where they have less room than they need. The editor shows
/// a place for each pin a person made room for that no pin fills.
struct MobileLayoutPinRun: View {
    // MARK: - Static Variables

    private static let placeRadius: CGFloat = 10
    private static let placeInset: CGFloat = 3

    // MARK: - Variables

    let piece: LayoutPiece
    let isDown: Bool
    let name: MobileLayoutPieceSummary
    let context: MobileLayoutPieceContext

    var body: some View {
        if let space = context.shownSpace, !context.spaceAccess.isLocked(space), let list = context.list(of: space) {
            let pins = space.shownPins
            let places = context.isArranging ? max(0, (context.sizing(of: piece)?.tileRows ?? 0) - pins.count) : 0
            let pitch = isDown ? MobileLayoutTabChip.height : MobileLayoutTabChip.pinWidth
            let length = CGFloat(pins.count + places) * pitch
            let line = isDown ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            ScrollView(isDown ? .vertical : .horizontal) {
                line {
                    ForEach(pins) { pin in
                        MobileLayoutTabChip(
                            row: SidebarRow(
                                id: pin.id, kind: .tab, parentFolderID: nil, depth: 0, members: [pin.id]),
                            list: list, look: .pin, context: context)
                    }
                    ForEach(0..<places, id: \.self) { _ in
                        BrowserPinnedTabPlace(cornerRadius: Self.placeRadius)
                            .padding(Self.placeInset)
                            .frame(width: MobileLayoutTabChip.pinWidth, height: MobileLayoutTabChip.height)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: isDown ? .vertical : .horizontal)
            .frame(maxWidth: isDown ? .infinity : length, maxHeight: isDown ? length : nil)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Pinned Tabs")
            // The editor keeps a place for them while a Space has none.
            .overlay { if pins.isEmpty, places == 0, context.isArranging { Image(systemName: name.symbol) } }
            // Across a bar one pin always shows, and the rest scroll.
            .frame(minWidth: (pins.isEmpty ? context.isArranging : !isDown) ? MobileLayoutTabChip.pinWidth : nil)
            .frame(minHeight: pins.isEmpty && context.isArranging ? MobileLayoutTabChip.height : nil)
        }
    }
}
