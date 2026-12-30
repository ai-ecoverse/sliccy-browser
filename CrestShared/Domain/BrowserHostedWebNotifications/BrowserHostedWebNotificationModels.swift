import Foundation

struct BrowserHostedWebNotificationDelivery: Equatable, Sendable {
    /// The most of a page's title and body a notification shows.
    static let maximumTitleLength = 200
    static let maximumBodyLength = 1_000

    let identifier: String
    let title: String
    let body: String
    let origin: SiteOrigin
    let isSilent: Bool
    /// The name of the extension that posted it, or nil for a page's, which
    /// goes by its site.
    var extensionName: String?

    /// Whom the person sees it is from.
    var sender: String { extensionName ?? origin.host }
}

enum BrowserHostedWebNotificationEvent: Equatable, Sendable {
    case clicked
}
