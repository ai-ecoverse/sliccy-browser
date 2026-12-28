import SwiftUI

/// The newest downloads, listed out of the Library button when the pointer
/// rests on it (``BrowserSidebarLibraryFlyoutRow``). Each row opens its file,
/// or picks it up under the pointer.
///
/// The core places the list (``LayoutLibraryListPlacement``) toward the
/// window's free room, as it does the Extensions list: up from a button in
/// the lower half of its region, down from one in the upper half. In a side
/// it spans the side; beside a rail it opens next to the rail, level with
/// the button; from a bar or the address field it drops from the button,
/// its end lined up with the button's toward the middle.
///
/// While the button piles up new files, those files are the list's: they
/// rise out of the pile into their rows, the newest into the row that lies
/// over the button, and the list comes in around them
/// (``BrowserSidebarLibraryStack``). An Open Library row stands farthest from
/// the button, since the button itself now opens the file. Otherwise the list
/// stands clear of the button, which still opens the Library. The newest
/// downloads stand nearest the button.
struct BrowserSidebarLibraryFlyout: View {
    // MARK: - Types

    /// Where the Library button lies and how it stands, which the list
    /// leaves it by.
    struct Corner {
        let bounds: Anchor<CGRect>
        let form: BrowserLayoutPieceForm
    }

    /// Where the Library button lies, so the list can grow out of it.
    struct CornerAnchor: PreferenceKey {
        static let defaultValue: Corner? = nil

        static func reduce(value: inout Corner?, nextValue: () -> Corner?) {
            value = value ?? nextValue()
        }
    }

    /// Where each row keeps its file's picture, so a piled file can land
    /// there.
    struct RowAnchors: PreferenceKey {
        static let defaultValue: [UUID: Anchor<CGRect>] = [:]

        static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
            value.merge(nextValue()) { current, _ in current }
        }
    }

    // MARK: - Static Variables

    /// The rounding of a row's highlight: the sidebar's own rows', which the
    /// list's corners follow at its inset, so the two curves keep one centre.
    static var rowCornerRadius: CGFloat {
        BrowserSidebarMetrics.layerCornerRadius(depth: 1)
    }

    // MARK: - Variables

    let browser: BrowserStore
    /// The shown Space's downloads as the corner offers them.
    let downloads: BrowserSidebarLibraryCorner
    /// The region the list is laid out over, and the Library button in it.
    let region: BrowserLayoutListRegion
    let presentation: BrowserSidebarLibraryFlyoutPresentation
    let openLibrary: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How tall the row nearest the button stands.
    @State private var nearestRowHeight: CGFloat = 0
    /// Whether the files have reached their rows, and the list has come in
    /// around them.
    @State private var hasLanded = false

    // MARK: - Actions - Drawing

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous)
        let list = placement
        let growsUp = list.growsUp
        VStack(spacing: 0) {
            if growsUp, !downloads.stacked.isEmpty {
                openLibraryRow
            }
            // The file nearest the button stands nearest it: lowest where the
            // list grows up, highest where it grows down.
            ForEach(growsUp ? downloads.listed.reversed() : downloads.listed, id: \.download.id) { row in
                let file = row.download
                BrowserSidebarLibraryFlyoutRow(
                    row: row, isPiled: downloads.stacked.contains { $0.download.id == file.id },
                    isCarried: presentation.carriedID == file.id,
                    hand: downloads.hand(for: file, presentation: presentation)
                )
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { height in
                    if file.id == nearestRowID { nearestRowHeight = height }
                }
            }
            if !growsUp, !downloads.stacked.isEmpty {
                openLibraryRow
            }
        }
        .padding(list.inset)
        .frame(width: max(0, list.width))
        .crestFloatingFlyoutStyle(in: shape)
        .crestElevation(.panel)
        // The list comes in around the files, which stay whole as they move.
        .opacity(hasLanded ? 1 : 0)
        .onHover(perform: presentation.pointerOnList)
        .onAppear {
            withAnimation(CrestMotion.utilityFanReveal.unlessReducingMotion(reduceMotion)) { hasLanded = true }
        }
        // Grows away from the edge nearest the button, which a frame as
        // large as the space holds in place.
        .offset(x: list.x, y: growsUp ? list.nearEdge - region.size.height : list.nearEdge)
        .frame(width: region.size.width, height: region.size.height, alignment: growsUp ? .bottomLeading : .topLeading)
    }

    private var openLibraryRow: some View {
        Button(action: openLibrary) {
            HStack(spacing: BrowserUtilityListMetrics.iconSpacing) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 15, weight: .medium))
                    .frame(
                        width: BrowserSidebarLibraryFlyoutRow.pictureStyle.iconSize,
                        height: BrowserUtilityListMetrics.iconSize)
                Text("Open Library")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, BrowserUtilityListMetrics.contentInset)
            .padding(.trailing, CrestSpacing.extraSmall)
            .padding(.vertical, CrestSpacing.small)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .crestHoverSurface(cornerRadius: Self.rowCornerRadius)
        .accessibilityIdentifier("library-flyout-open-library")
    }

    /// The row nearest the button, which lies over it while files pile.
    private var nearestRowID: UUID? {
        downloads.listed.first?.download.id
    }

    // MARK: - Actions - Placement

    /// Where the core places the list beside the button.
    private var placement: LayoutLibraryListPlacement {
        let query = OpenLibraryList(
            facts: region.facts, nearestRowHeight: Double(nearestRowHeight), piles: !downloads.stacked.isEmpty)
        return (try? browser.core.query(query))
            ?? LayoutLibraryListPlacement(
                x: region.control.minX, width: region.control.width, nearEdge: region.control.maxY, growsUp: false,
                inset: 0)
    }
}
