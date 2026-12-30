import SwiftUI

/// A download in the Library button's list: its picture, name and state. A
/// finished file's row opens the file, or picks it up under the pointer, its
/// picture lifted from where it lies in the row
/// (``BrowserDownloadFilePickUp``).
///
/// A file that rose out of the button's pile keeps its picture's place free,
/// since the piled file itself lands there above the list
/// (``BrowserSidebarLibraryStack``).
struct BrowserSidebarLibraryFlyoutRow: View {
    // MARK: - Static Variables

    static let pictureStyle = BrowserDownloadThumbnail.Style.pile

    /// The row's own space, where its picture's place is measured.
    private nonisolated static let space = "library-flyout-row"

    // MARK: - Variables

    let row: DownloadRowPresentation
    /// Whether the file rose out of the pile, which draws its picture.
    let isPiled: Bool
    /// Whether the file's picture travels with the pointer.
    let isCarried: Bool
    let hand: BrowserDownloadFilePickUp.Hand

    @State private var pictureFrame: CGRect = .zero
    @State private var isPressed = false

    private var file: DownloadState { row.download }

    // MARK: - Actions - Drawing

    @ViewBuilder
    var body: some View {
        let label = BrowserDownloadRowLabel(row: row, picture: picture)
        if let fileURL = file.finishedFileURL {
            Button(action: hand.open) {
                label
            }
            .buttonStyle(.plain)
            .coordinateSpace(.named(Self.space))
            .overlay {
                BrowserDownloadFilePickUp(
                    fileURL: fileURL, picture: BrowserDownloadThumbnail(row: row, style: Self.pictureStyle),
                    pictureFrame: pictureFrame, hand: pressing)
            }
            .crestHoverSurface(cornerRadius: BrowserSidebarLibraryFlyout.rowCornerRadius, isPressed: isPressed)
            .accessibilityLabel(Text(DownloadDestination.open.title))
            .accessibilityValue(Text(verbatim: file.filename))
        } else {
            label
                .accessibilityElement(children: .combine)
        }
    }

    /// The file's picture, or the free place the piled file lands in.
    private var picture: some View {
        Group {
            if isPiled {
                Color.clear
                    .frame(width: Self.pictureStyle.iconSize, height: Self.pictureStyle.iconSize)
            } else {
                BrowserDownloadThumbnail(row: row, style: Self.pictureStyle)
                    .crestElevation(.control)
                    .opacity(isCarried ? 0 : 1)
            }
        }
        .anchorPreference(key: BrowserSidebarLibraryFlyout.RowAnchors.self, value: .bounds) { [file.id: $0] }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(Self.space))
        } action: { frame in
            pictureFrame = frame
        }
    }

    /// The hand, with the row giving under the pressed button.
    private var pressing: BrowserDownloadFilePickUp.Hand {
        var hand = hand
        let press = hand.press
        hand.press = { isDown in
            isPressed = isDown
            press(isDown)
        }
        return hand
    }
}
