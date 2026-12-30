import SwiftUI

/// The new files waiting in the Library button, drawn as a little pile over
/// it: the newest on top, and the ones under it turned aside so they read as
/// things set down on one another. The top one rises a little to the pointer
/// resting on the button and settles back as it is pressed.
///
/// Each file is one object wherever it goes. When the button's list opens,
/// the files rise out of the pile into their rows, growing and straightening
/// as they go, and settle back onto the pile as it closes; nothing fades or
/// swaps on the way. A file picked up leaves its place empty while its
/// picture travels with the pointer. The pile lies above the list so the
/// files land in its rows, and takes no clicks: the button and the rows under
/// it do.
struct BrowserSidebarLibraryStack: View {
    // MARK: - Static Variables

    /// How large a piled file lies: nearly as large as the button it lies
    /// on, so a photo or a page reads at a glance.
    static let pileSize: CGFloat = 28

    /// How the files under the top one lie: turned aside and set off, so the
    /// pile shows each edge.
    private static let underneath: [(angle: Angle, offset: CGSize)] = [
        (.degrees(-11), CGSize(width: -3, height: -1)),
        (.degrees(10), CGSize(width: 3, height: -2)),
    ]
    private static let style = BrowserDownloadThumbnail.Style.pile
    /// How much the top file rises to the pointer resting on it.
    private static let raisedScale: CGFloat = 1.08

    // MARK: - Variables

    /// The files, newest first.
    let files: [DownloadRowPresentation]
    /// The Library button's frame, where the pile lies.
    let corner: CGRect
    /// The size of the space the pile and the list are laid out in.
    let space: CGSize
    /// Where each file's row keeps its picture, while the list shows.
    let rows: [UUID: CGRect]
    /// Whether the pointer rests on the button.
    let isRaised: Bool
    let pressedID: UUID?
    /// The file whose picture travels with the pointer.
    let carriedID: UUID?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        ZStack {
            ForEach(Array(files.enumerated()), id: \.element.download.id) { index, row in
                let file = row.download
                let center = center(of: file, at: index)
                BrowserDownloadThumbnail(row: row, style: Self.style)
                    .crestElevation(.control)
                    .scaleEffect(scale(of: file, at: index))
                    .rotationEffect(rows[file.id] == nil ? Self.angle(at: index) : .zero)
                    .opacity(file.id == carriedID ? 0 : 1)
                    .position(center)
                    .zIndex(Double(files.count - index))
                    // A file arriving grows in where it lies.
                    .transition(
                        .scale(scale: CrestMotion.entranceScale, anchor: anchor(at: center)).combined(with: .opacity)
                    )
                    .accessibilityHidden(true)
            }
        }
        .frame(width: space.width, height: space.height)
        .animation(CrestMotion.utilityFanReveal.unlessReducingMotion(reduceMotion), value: rows)
        .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: files.map(\.download.id))
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isRaised)
        .animation(CrestMotion.press.unlessReducingMotion(reduceMotion), value: pressedID)
    }

    // MARK: - Actions - Lying

    /// How the file at `index` of the pile lies: the top one square, the
    /// ones under it turned aside.
    private static func angle(at index: Int) -> Angle {
        index == 0 ? .zero : underneath[(index - 1) % underneath.count].angle
    }

    private static func offset(at index: Int) -> CGSize {
        index == 0 ? .zero : underneath[(index - 1) % underneath.count].offset
    }

    /// Where the file lies: in its row while the list shows, or on the pile.
    private func center(of file: DownloadState, at index: Int) -> CGPoint {
        if let row = rows[file.id] { return CGPoint(x: row.midX, y: row.midY) }
        let offset = Self.offset(at: index)
        return CGPoint(x: corner.midX + offset.width, y: corner.midY + offset.height)
    }

    /// Where `point` lies in the space, as a unit point.
    private func anchor(at point: CGPoint) -> UnitPoint {
        UnitPoint(x: point.x / max(space.width, 1), y: point.y / max(space.height, 1))
    }

    /// How large the file shows: whole in its row, or piled, the top one
    /// raised to a resting pointer until it is pressed.
    private func scale(of file: DownloadState, at index: Int) -> CGFloat {
        guard rows[file.id] == nil else { return 1 }
        let piled = Self.pileSize / (Self.style.frame?.width ?? Self.pileSize)
        let isRaised = index == 0 && isRaised && pressedID != file.id
        return isRaised ? piled * Self.raisedScale : piled
    }
}
