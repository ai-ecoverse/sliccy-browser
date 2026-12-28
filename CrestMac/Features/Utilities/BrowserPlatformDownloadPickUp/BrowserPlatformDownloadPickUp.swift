import SwiftUI

extension EnvironmentValues {
    /// Whether the download's picture travels with the pointer, so its place
    /// shows empty.
    @Entry var browserDownloadPictureIsCarried = false
}

/// Lays a finished download's row or tile open to the hand, as the Library
/// button's pile does (``BrowserDownloadFilePickUp``): a click opens the file,
/// and a drag lifts the file's very picture from where it lies, marked by
/// ``BrowserPlatformDownloadPickUpPicture``, and hands the file itself on.
///
/// A download without a finished file on disk is not picked up at all; the
/// row stays a plain button rather than starting a drag that could deliver
/// nothing.
struct BrowserPlatformDownloadPickUp: ViewModifier {
    // MARK: - Variables

    let row: DownloadRowPresentation
    let style: BrowserDownloadThumbnail.Style
    let open: () -> Void

    @State private var isCarried = false

    // MARK: - Actions - Rendering

    @ViewBuilder
    func body(content: Content) -> some View {
        if let fileURL = row.download.finishedFileURL {
            content
                .environment(\.browserDownloadPictureIsCarried, isCarried)
                .overlayPreferenceValue(BrowserDownloadFilePickUp.PictureAnchor.self) { anchor in
                    GeometryReader { proxy in
                        BrowserDownloadFilePickUp(
                            fileURL: fileURL, picture: BrowserDownloadThumbnail(row: row, style: style),
                            pictureFrame: anchor.map { proxy[$0] } ?? .zero,
                            hand: BrowserDownloadFilePickUp.Hand(
                                open: open, lift: { isCarried = true }, put: { _ in isCarried = false }))
                    }
                }
        } else {
            content
        }
    }
}
