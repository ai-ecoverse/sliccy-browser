import Foundation

extension BrowserBlockedPopupNotice {
    /// The generator cannot yet carry a string argument on a set's text, so
    /// the title that names the host stays here.
    var title: String {
        status.offersAllow
            ? String(localized: "Pop-up blocked for \(origin.host)")
            : String(localized: "Pop-ups allowed for \(origin.host)")
    }

    var guidance: String {
        String(localized: status.guidance)
    }

    func chromeAccessibilityLabel(surfaceName: LocalizedStringResource) -> String {
        "\(title). \(String(localized: surfaceName))"
    }
}
