import Foundation

/// Why Crest did not do what a shortcut asked, in words the person running
/// it reads and can act on.
struct BrowserAutomationFailure: LocalizedError, Sendable {
    // MARK: - Static Variables

    static let notOpen = Self(String(localized: "Crest isn’t open. Open it and try again."))
    static let invalidArguments = Self(String(localized: "The arguments must be a JSON object."))
    static let noPage = Self(String(localized: "The tab’s page could not be loaded."))
    static let notWebPage = Self(String(localized: "The tab doesn’t show a web page."))
    static let timedOut = Self(String(localized: "The page took too long to answer."))
    static let unreadable = Self(String(localized: "The page answered something Crest can’t read."))
    static let unsupportedAddress = Self(String(localized: "Shortcuts can open only http and https addresses."))
    static let spaceUnavailable = Self(String(localized: "That Space isn’t one shortcuts can use."))
    static let noShownTab = Self(String(localized: "No Crest window shows a tab shortcuts can use."))
    static let noWindow = Self(String(localized: "Crest couldn’t open a window."))
    static let pinnedOrSaved = Self(
        String(localized: "Shortcuts can close only open tabs, never pinned or saved ones."))
    static let stillOpen = Self(String(localized: "The page asked whether to leave, so the tab is still open."))
    static let uncleanable = Self(String(localized: "Crest couldn’t clean that address."))

    // MARK: - Variables

    let message: String

    var errorDescription: String? { message }

    // MARK: - Initializers

    init(_ message: String) {
        self.message = message
    }

    // MARK: - Actions - Failures

    static func rejected(_ rejection: Rejection) -> Self {
        Self(rejection.explanation)
    }

    static func declined(_ name: String) -> Self {
        Self(String(localized: "You didn’t allow this shortcut to use \(name)."))
    }

    static func missing(_ name: String) -> Self {
        Self(String(localized: "The page doesn’t offer \(name) now."))
    }

    static func changed(_ name: String) -> Self {
        Self(String(localized: "The page changed before \(name) could run."))
    }

    static func canceled(_ name: String) -> Self {
        Self(String(localized: "The page cancelled \(name)."))
    }

    static func spaceLocked(_ name: String) -> Self {
        Self(String(localized: "The \(name) Space is locked. Unlock it in Crest first."))
    }

    static func failed(_ name: String, _ detail: String) -> Self {
        Self(String(localized: "\(name) failed: \(detail)"))
    }
}
