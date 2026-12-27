import SwiftUI

extension View {
    /// Lays a finished download's row or tile open to the hand where the
    /// platform lets a file be dragged out (``BrowserPlatformDownloadPickUp``):
    /// a click opens the file, and a drag lifts the file's very picture,
    /// marked by ``browserDownloadPickUpPicture()``, and hands the file itself
    /// to a folder, a page or an app.
    func browserDownloadFilePickUp(
        _ row: DownloadRowPresentation, style: BrowserDownloadThumbnail.Style, open: @escaping () -> Void
    ) -> some View {
        modifier(BrowserPlatformDownloadPickUp(row: row, style: style, open: open))
    }

    /// Marks the picture of a download that ``browserDownloadFilePickUp(_:style:open:)``
    /// lifts.
    func browserDownloadPickUpPicture() -> some View {
        modifier(BrowserPlatformDownloadPickUpPicture())
    }
}
