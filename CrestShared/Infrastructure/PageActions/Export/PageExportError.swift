import Foundation

/// Why a page could not be exported or printed, in words for the person.
struct BrowserPageExportError: LocalizedError {
    // MARK: - Static Variables

    static let pageUnavailable = Self(message: "There is no loaded page to export.")
    static let printUnprepared = Self(message: "The page could not be prepared for printing.")
    static let documentUnreadable = Self(message: "The PDF couldn’t be read.")

    // MARK: - Variables

    let message: LocalizedStringResource

    var errorDescription: String? { String(localized: message) }
}
