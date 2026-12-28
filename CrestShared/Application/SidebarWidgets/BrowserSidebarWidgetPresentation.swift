import Foundation

/// What a sidebar card shows: the kind of widget and the state it draws.
enum BrowserSidebarWidgetPresentation: Equatable, Sendable {
    case nowPlaying(BrowserMediaSessionSnapshot)
    case softwareUpdate(BrowserSoftwareUpdateWidgetSnapshot)

    // MARK: - Variables

    /// The widget's name, as a button that opens its card names it.
    var title: String {
        switch self {
        case .nowPlaying: String(localized: "Now Playing")
        case .softwareUpdate: String(localized: "Software Update")
        }
    }

    /// The symbol a button that opens the card shows where there is no
    /// artwork to show.
    var symbol: String {
        switch self {
        case .nowPlaying: "music.note"
        case .softwareUpdate: "arrow.down.app"
        }
    }

    /// The card as the deck's page indicator names it to assistive
    /// technologies, after its position.
    var deckDescription: String {
        switch self {
        case .nowPlaying(let session): String(localized: "Now Playing, \(session.ownerDisplayTitle)")
        case .softwareUpdate: String(localized: "Update Available")
        }
    }
}
