import Foundation

/// What a page's engine says its document plays, before the core decides what
/// it means. `sequence` grows with each report of the document.
struct BrowserMediaSessionPageEvent: Equatable, Sendable {
    let documentIdentifier: String
    let sequence: Int64
    let location: String
    let isInvalidated: Bool
    let hasActiveSession: Bool
    let title: String?
    let artist: String?
    let album: String?
    let artworkData: Data?
    let playbackState: MediaPlaybackState
    let isAudible: Bool
    let isMuted: Bool
    let availableActions: Set<MediaSessionAction>
}

/// Reads an event from the message a page's bridge posts, within bounds that
/// keep an oversized one from leaving the page.
enum BrowserMediaSessionPageEventDecoder {
    static let maximumTextLength = 512
    static let maximumDocumentIdentifierLength = BrowserContentMessage.maximumIdentityBytes
    static let maximumLocationLength = 4_096
    /// Preserve standards-provided artwork bytes whenever they fit the bounded
    /// native payload. Only a larger page resource is rasterized by the bridge.
    static let maximumArtworkInputBytes = 8 * 1_024 * 1_024
    static let maximumArtworkBytes = 4 * 1_024 * 1_024
    static let maximumArtworkDataURLCharacters = 5_600_128
    static let maximumArtworkSourceCharacters = 11_200_256
    static let maximumOversizeArtworkPixelSize = 2_048

    static func decode(_ body: Any) -> BrowserMediaSessionPageEvent? {
        guard let body = body as? [String: Any],
            (body["version"] as? Int) == 1,
            let documentIdentifier = boundedString(
                body["documentIdentifier"],
                maximum: maximumDocumentIdentifierLength
            ),
            let sequenceNumber = body["sequence"] as? NSNumber,
            let location = boundedString(
                body["location"],
                maximum: maximumLocationLength
            )
        else { return nil }

        let actions = Set(
            (body["actions"] as? [String] ?? []).compactMap(
                MediaSessionAction.init(pageName:)
            )
        )
        let playbackState =
            MediaPlaybackState(pageName: body["playbackState"] as? String ?? "") ?? MediaPlaybackState.none
        return BrowserMediaSessionPageEvent(
            documentIdentifier: documentIdentifier,
            sequence: sequenceNumber.int64Value,
            location: location,
            isInvalidated: body["invalidated"] as? Bool == true,
            hasActiveSession: body["active"] as? Bool == true,
            title: boundedString(body["title"], maximum: maximumTextLength),
            artist: boundedString(body["artist"], maximum: maximumTextLength),
            album: boundedString(body["album"], maximum: maximumTextLength),
            artworkData: artworkData(
                fromDataURL: body["artworkDataURL"] as? String
            ),
            playbackState: playbackState,
            isAudible: body["audible"] as? Bool == true,
            isMuted: body["muted"] as? Bool == true,
            availableActions: actions
        )
    }

    static func artworkData(fromDataURL dataURL: String?) -> Data? {
        guard let dataURL,
            dataURL.count <= maximumArtworkDataURLCharacters,
            dataURL.hasPrefix("data:image/png;base64,")
                || dataURL.hasPrefix("data:image/jpeg;base64,")
                || dataURL.hasPrefix("data:image/webp;base64,")
        else { return nil }
        guard let comma = dataURL.firstIndex(of: ",") else { return nil }
        let encoded = String(dataURL[dataURL.index(after: comma)...])
        guard let data = Data(base64Encoded: encoded),
            data.count <= maximumArtworkBytes
        else { return nil }
        return data
    }

    private static func boundedString(
        _ value: Any?,
        maximum: Int
    ) -> String? {
        guard let value = value as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximum else { return nil }
        return trimmed
    }
}
