import Foundation

struct BrowserSidebarWidgetKindID: RawRepresentable, Hashable, Sendable {
    let rawValue: String

    static let nowPlaying = Self(rawValue: "crest.now-playing")
    static let softwareUpdate = Self(rawValue: "crest.software-update")
}

struct BrowserSidebarWidgetID: Hashable, Identifiable, Sendable {
    let kindID: BrowserSidebarWidgetKindID
    let instanceID: String

    var id: String { "\(kindID.rawValue):\(instanceID)" }
}

struct BrowserSidebarWidgetPlatform: OptionSet, Hashable, Sendable {
    let rawValue: Int

    static let macOS = Self(rawValue: 1 << 0)
    static let mobile = Self(rawValue: 1 << 1)
    static let all: Self = [.macOS, .mobile]

    #if os(macOS)
        static let current = Self.macOS
    #else
        static let current = Self.mobile
    #endif
}

struct BrowserSidebarWidgetCapabilities: OptionSet, Hashable, Sendable {
    let rawValue: Int

    /// The shell has a sidebar that remains beside web content.
    static let persistentSidebar = Self(rawValue: 1 << 0)
    /// Standard page Media Session state can be observed and controlled.
    static let mediaSessions = Self(rawValue: 1 << 1)
    /// This build is distributed directly and owns a Sparkle updater.
    static let directSoftwareUpdates = Self(rawValue: 1 << 2)
}

struct BrowserSidebarWidgetRegistration: Equatable, Identifiable, Sendable {
    let id: BrowserSidebarWidgetKindID
    let settingsTitle: String
    let order: Int
    let platforms: BrowserSidebarWidgetPlatform
    let requiredCapabilities: BrowserSidebarWidgetCapabilities
    let instanceLimit: BrowserSidebarWidgetInstanceLimit
    let visibility: BrowserSidebarWidgetVisibility
}

extension BrowserSidebarWidgetRegistration {
    static let nowPlaying = Self(
        id: .nowPlaying,
        settingsTitle: String(localized: "Now Playing"),
        order: 200,
        platforms: .all,
        requiredCapabilities: [.mediaSessions],
        instanceLimit: .multiple,
        visibility: .userControllable
    )

    static let softwareUpdate = Self(
        id: .softwareUpdate,
        settingsTitle: String(localized: "Software Update"),
        order: 100,
        platforms: .macOS,
        requiredCapabilities: [.directSoftwareUpdates],
        instanceLimit: .single,
        visibility: .mandatory
    )
}

struct BrowserMediaSessionID: Hashable, Identifiable, Sendable {
    let pageID: UUID
    let documentIdentifier: String

    var id: String {
        "\(pageID.uuidString.lowercased()):\(documentIdentifier)"
    }
}

struct BrowserMediaSessionSnapshot: Equatable, Identifiable, Sendable {
    let id: BrowserMediaSessionID
    let owner: BrowserTabRuntimeAssignment
    /// The owning tab's Crest-visible name, including a reader-supplied custom
    /// title. This is intentionally independent of page playback metadata.
    let ownerTitle: String?
    let title: String?
    let artist: String?
    let album: String?
    let artworkData: Data?
    let playbackState: MediaPlaybackState
    let isAudible: Bool
    /// Every media element the page has surfaced is muted. Distinct from
    /// `isAudible`, which also goes false for paused or zero-volume playback.
    let isMuted: Bool
    let availableActions: Set<MediaSessionAction>
    let orderingOrdinal: UInt64
    /// The person hid the session's card. The session goes on, and so does its
    /// tab's mark.
    var isHidden = false
    /// What the tab's mark says about the sound its page plays, or nil while it
    /// plays none.
    var status: TabStatusKind?

    var ownerDisplayTitle: String { ownerTitle ?? String(localized: "Media tab") }

    var mediaDisplayTitle: String { title ?? String(localized: "Media from this tab") }

    /// System Now Playing still needs a single primary title. Prefer the
    /// standards-provided media title, with the stable tab title as its fallback.
    var displayTitle: String { title ?? ownerTitle ?? String(localized: "Untitled media") }

    var secondaryMetadata: String? {
        [artist, album]
            .compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }
            .joined(separator: " · ")
            .nilIfEmpty
    }
}

struct BrowserSoftwareUpdateWidgetSnapshot: Equatable, Sendable {
    let phase: BrowserSoftwareUpdatePhase
    let title: String
    let version: String?
    let build: String?
    let informationURL: URL?
    let message: LocalizedStringResource?
    let progress: Double?
    let isInformationOnly: Bool
    let allowsInstallation: Bool
    let allowsSkipping: Bool
    let allowsCancellation: Bool
    let allowsInstallAndRelaunch: Bool
    let allowsInstallationRetry: Bool
    let isFixture: Bool
}

struct BrowserSidebarWidgetInstance: Equatable, Identifiable, Sendable {
    // MARK: - Variables

    let id: BrowserSidebarWidgetID
    let orderingOrdinal: UInt64
    let presentation: BrowserSidebarWidgetPresentation
    let availableActions: Set<BrowserSidebarWidgetAction>

    /// What a compact face titles the widget: what plays, or where the
    /// update stands.
    var faceTitle: String {
        switch presentation {
        case .nowPlaying(let session): session.mediaDisplayTitle
        case .softwareUpdate(let update):
            update.phase.isTitledByUpdate ? update.title : String(localized: update.phase.title)
        }
    }

    /// The step an update waits on: its card's primary button, where it
    /// performs rather than opening a page.
    var updateStep: BrowserSidebarWidgetAction? {
        availableActions
            .filter { $0.cardButton?.isProminent == true && $0.cardButton?.opensReleasePage == false }
            .max { ($0.cardButton?.priority ?? 0) < ($1.cardButton?.priority ?? 0) }
    }
}
