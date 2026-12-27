import SwiftUI

/// Touch rows hand a download on through Share and Save to Files, not by
/// dragging it out.
struct BrowserPlatformDownloadPickUp: ViewModifier {
    let row: DownloadRowPresentation
    let style: BrowserDownloadThumbnail.Style
    let open: () -> Void

    func body(content: Content) -> some View {
        content
    }
}
