import Foundation

/// Site Controls a command opens over the window, for one page: on one of
/// their own pages, such as its QR code, or at the root.
struct MobileSiteControlsRequest: Identifiable {
    let id = UUID()
    let page: MobileBrowserPage
    let destination: SiteControlsPage?
}
