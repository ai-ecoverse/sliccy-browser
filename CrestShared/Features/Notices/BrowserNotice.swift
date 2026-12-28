import Foundation

/// A transient message at the top of a browser window. It asks nothing of the
/// person: anything that needs a decision is a dialog, and everything else
/// that Crest reports — a copy, a zoom change, an action that could not run —
/// is one of these. It may offer one action that follows from what it reports,
/// such as opening a site whose protected video needs another engine there.
struct BrowserNotice: Equatable, Hashable {
    // MARK: - Static Variables

    static let urlCopied = worded(by: .copiedURL)
    static let copied = worded(by: .copied)

    static let openedInBackgroundTab = BrowserNotice(
        message: String(localized: "Opened in Background Tab"),
        systemImage: "plus.square.on.square"
    )

    /// A download started in a window where its icon has nowhere to fly: the
    /// sidebar is hidden or Reduce Motion is on.
    static let downloadStarted = BrowserNotice(
        message: String(localized: "Download started"),
        systemImage: "arrow.down.circle"
    )

    /// The layout editor waits while a site asks for a permission, so the
    /// request keeps the place it asks from.
    static let layoutWaitsOnPermission = BrowserNotice(
        message: String(localized: "Answer the site’s request before customizing the layout"),
        systemImage: "hand.raised"
    )

    /// A palette or Start Page field could not open what the person picked.
    static let pickRefused = failure(String(localized: "Couldn’t open that"))

    /// The symbol a finished download is shown with, in the window's notice
    /// and in a Quick Window's download card.
    static let downloadFinishedSymbol = "checkmark.circle.fill"

    // MARK: - Variables

    let message: String
    let systemImage: String
    var action: BrowserNoticeAction?
    /// What VoiceOver reads when the words alone would leave out what they
    /// report, as a bare zoom percentage does; nil reads the message.
    var accessibilityLabel: String?
    /// Whether the notice waits while the Space manager stands over the
    /// window, whose bar it would cover, and shows once it has gone. One that
    /// reports what the person just did shows at once.
    var waitsForSpaceManager = false

    /// Long enough to read: short confirmations leave quickly, sentences stay,
    /// and one that offers an action stays longest, so the person can take it.
    var duration: Duration {
        guard action == nil else { return BrowserRootMetrics.noticeLongestDuration }
        let reading = Duration.milliseconds(message.count * 60)
        return min(max(BrowserRootMetrics.noticeDuration, reading), BrowserRootMetrics.noticeLongestDuration)
    }

    // MARK: - Actions - Notices

    /// The core's `notice`, in its words and with its symbol.
    static func worded(by notice: ToastNotice) -> BrowserNotice {
        BrowserNotice(message: String(localized: notice.text), systemImage: notice.symbol)
    }

    /// What the window says once `filename` has finished downloading, with
    /// an Open action where the platform has `open` for the file.
    static func downloadFinished(_ filename: String, open: (@MainActor () -> Void)? = nil) -> BrowserNotice {
        BrowserNotice(
            message: String(localized: "Downloaded \(filename)"),
            systemImage: downloadFinishedSymbol,
            action: open.map { BrowserNoticeAction(title: String(localized: "Open"), perform: $0) }
        )
    }

    /// What the window says once open tabs went to the Archive together, as
    /// `offer` reports it, offering `undo`, which takes that back.
    static func archived(_ offer: OfferClearUndo, undo: @escaping @MainActor () -> Void) -> BrowserNotice {
        BrowserNotice(
            message: offer.message,
            systemImage: "archivebox",
            action: BrowserNoticeAction(title: String(localized: MenuLabel.undo.text), perform: undo)
        )
    }

    /// What the window says once `count` passwords moved to the Space `spaceName`.
    static func passwordsMoved(count: Int, to spaceName: String) -> BrowserNotice {
        BrowserNotice(
            message: String(localized: "Moved \(count) passwords to \(spaceName)"),
            systemImage: "arrow.forward.circle.fill"
        )
    }

    static let cardSaved = BrowserNotice(
        message: String(localized: "Card Saved"), systemImage: "checkmark.circle.fill")

    static let addressSaved = BrowserNotice(
        message: String(localized: "Address Saved"), systemImage: "checkmark.circle.fill")

    /// The page's zoom, as `label` names it.
    static func pageZoom(_ label: String) -> BrowserNotice {
        BrowserNotice(
            message: label, systemImage: "textformat.size",
            accessibilityLabel: String(localized: "Page zoom \(label)"))
    }

    /// What the window says once clearing one site's `category` ended:
    /// cleared by every engine, or not.
    static func siteData(_ category: BrowsingDataCategory, cleared: Bool) -> BrowserNotice {
        let title = (cleared ? category.clearedTitle : category.failedTitle) ?? category.title
        return BrowserNotice(
            message: String(localized: title),
            systemImage: cleared ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
    }

    /// A palette or Start Page field could not run `command`, which the
    /// person picked.
    static func commandRefused(_ command: BrowserCommand) -> BrowserNotice {
        failure(String(localized: "Couldn’t run “\(command.title())”"))
    }

    /// A page kept `shortcut`, and pressing it again runs `command`.
    static func pressAgain(_ shortcut: BrowserShortcut, for command: BrowserCommand) -> BrowserNotice {
        BrowserNotice(
            message: String(localized: "Press \(shortcut.displayString) Again to \(command.title())"),
            systemImage: "keyboard",
            accessibilityLabel: String(localized: "Press \(shortcut.spokenDescription) again to \(command.title())"))
    }

    /// An action that could not run, with `reason` saying why.
    static func failure(_ reason: String) -> BrowserNotice {
        BrowserNotice(message: reason, systemImage: "exclamationmark.triangle.fill")
    }
}
