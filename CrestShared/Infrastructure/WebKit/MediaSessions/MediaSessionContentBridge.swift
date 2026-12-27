import Foundation
import WebKit

@MainActor
enum BrowserMediaSessionContentBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestMediaSession"
    static let contentWorld = WKContentWorld.page
    static let runsInMainFrameOnly = true

    static let source = BrowserPageScript(
        "media-session",
        values: [
            "/*__CREST_MEDIA_PLAYER_POLICY__*/": BrowserPageScript.mediaPlayerPolicy.source,
            "__CREST_MAXIMUM_ARTWORK_SOURCE_CHARACTERS__":
                "\(BrowserMediaSessionPageEventDecoder.maximumArtworkSourceCharacters)",
            "__CREST_MAXIMUM_OVERSIZE_ARTWORK_PIXEL_SIZE__":
                "\(BrowserMediaSessionPageEventDecoder.maximumOversizeArtworkPixelSize)",
            "__CREST_MAXIMUM_ARTWORK_BYTES__": "\(BrowserMediaSessionPageEventDecoder.maximumArtworkBytes)",
            "__CREST_MAXIMUM_ARTWORK_INPUT_BYTES__": "\(BrowserMediaSessionPageEventDecoder.maximumArtworkInputBytes)",
            "__CREST_MAXIMUM_ARTWORK_DATA_URL_CHARACTERS__":
                "\(BrowserMediaSessionPageEventDecoder.maximumArtworkDataURLCharacters)",
        ]
    ).source
}
