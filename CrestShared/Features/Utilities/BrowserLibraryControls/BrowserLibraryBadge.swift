import SwiftUI

/// The marks on a Library row's or tile's icon that say which records it
/// stands for: History's, Archive's or Downloads' symbol on a small disc in
/// the record's color, a page that is in History and the archive carrying
/// both. Each mark is cut into the icon under it, and into the mark before
/// it, so it reads on any picture and on every Space's colors without a rim
/// of its own. Only a view that lists more than one kind of record marks its
/// rows; a view of one kind already says what they are.
struct BrowserLibraryBadge: ViewModifier {
    // MARK: - Types

    /// One record a mark stands for: its list, its color and the glyph the
    /// disc carries.
    private struct Record {
        let surface: BrowserUtilitySurface
        let tint: Color
        var glyph: String?

        var symbol: String { glyph ?? surface.systemImage }
    }

    // MARK: - Static Variables

    /// A mark on a row's icon.
    static let rowSize: CGFloat = 12
    /// A mark on a tile's larger icon.
    static let tileSize: CGFloat = 15
    /// The gap cut around a mark, which parts it from what lies under it.
    private static let cut: CGFloat = 1.5

    // MARK: - Variables

    let item: BrowserUtilityListItem
    let size: CGFloat
    /// Whether the marks stand inside the icon's corner, as on a picture
    /// that fills its tile's card, rather than reaching past it.
    let staysInside: Bool

    @Environment(\.libraryMarksRecords) private var marksRecords

    /// The records the item stands for, from the leading mark to the
    /// trailing one.
    private var records: [Record] {
        let history = Record(surface: .history, tint: CrestBrandTheme.accent)
        switch item {
        case .archive(_, _, let visit, _):
            let archive = Record(surface: .archive, tint: CrestBrandTheme.label)
            return visit == nil ? [archive] : [history, archive]
        case .history:
            return [history]
        case .download:
            // The disc stands in for the list's circle.
            return [Record(surface: .downloads, tint: CrestColor.success, glyph: "arrow.down")]
        }
    }

    /// How far a mark reaches past the icon's corner, or stands in from it.
    private var reach: CGFloat { staysInside ? -CrestSpacing.small : (size * 0.3).rounded() }
    /// How far apart the centers of two marks side by side stand.
    private var step: CGFloat { (size * 0.75).rounded() }

    // MARK: - Actions - Drawing

    @ViewBuilder
    func body(content: Content) -> some View {
        if marksRecords {
            let records = records
            content
                .mask {
                    ZStack(alignment: .bottomTrailing) {
                        Rectangle()
                        ForEach(records.indices, id: \.self) { index in
                            cut(at: records.count - 1 - index).blendMode(.destinationOut)
                        }
                    }
                    .compositingGroup()
                }
                .overlay(alignment: .bottomTrailing) {
                    ZStack(alignment: .bottomTrailing) {
                        ForEach(records.indices, id: \.self) { index in
                            let place = records.count - 1 - index
                            cut(at: place).blendMode(.destinationOut)
                            mark(records[index]).offset(offset(at: place))
                        }
                    }
                    .compositingGroup()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        } else {
            content
        }
    }

    private func mark(_ record: Record) -> some View {
        Image(systemName: record.symbol)
            .font(.system(size: size * 0.55, weight: .bold))
            .foregroundStyle(CrestBrandTheme.canvas)
            .frame(width: size, height: size)
            .background(record.tint, in: Circle())
    }

    /// The circle cut around the mark at `place`, counted from the trailing
    /// mark.
    private func cut(at place: Int) -> some View {
        let offset = offset(at: place)
        return Circle()
            .frame(width: size + 2 * Self.cut, height: size + 2 * Self.cut)
            .offset(x: offset.width + Self.cut, y: offset.height + Self.cut)
    }

    /// Where the mark at `place`, counted from the trailing mark, stands
    /// from the icon's bottom trailing corner.
    private func offset(at place: Int) -> CGSize {
        CGSize(width: reach - CGFloat(place) * step, height: reach)
    }
}

extension View {
    /// Marks this icon with the records `item` stands for, where the list
    /// shows more than one kind.
    func browserLibraryBadge(
        _ item: BrowserUtilityListItem, size: CGFloat = BrowserLibraryBadge.rowSize, staysInside: Bool = false
    ) -> some View {
        modifier(BrowserLibraryBadge(item: item, size: size, staysInside: staysInside))
    }
}

extension EnvironmentValues {
    /// Whether the list shows more than one kind of record, so its icons
    /// mark which each row is.
    @Entry var libraryMarksRecords = false
}
