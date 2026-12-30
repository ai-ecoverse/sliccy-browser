import Foundation

/// What the window says once a capture of its page ended.
extension BrowserNotice {
    // MARK: - Static Variables

    static let captureCopied = finishedCapture(String(localized: "Capture Copied"))
    static let captureFailed = failure(String(localized: "Couldn’t Capture Page"))
    static let fullPageCaptureCopied = finishedCapture(String(localized: "Full Page Capture Copied"))
    static let fullPageCaptureFailed = failure(String(localized: "Couldn’t Capture Full Page"))
    static let portraitCaptureSaved = finishedCapture(String(localized: "Portrait Capture Saved"))
    static let portraitCaptureFailed = failure(String(localized: "Couldn’t Save Portrait Capture"))

    // MARK: - Actions - Notices

    private static func finishedCapture(_ message: String) -> BrowserNotice {
        BrowserNotice(message: message, systemImage: "checkmark.circle.fill")
    }
}
