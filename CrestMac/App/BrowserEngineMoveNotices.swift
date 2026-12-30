import Foundation

/// Offers another engine for protected video the page's own engine cannot
/// play. The page stays, with its sign-in, until the person takes the offer.
@MainActor
final class BrowserEngineMoveNotices {
    // MARK: - Types

    /// An offer's notice, and the window's notices it shows in.
    private struct Posted {
        let notice: BrowserNotice
        weak var notices: BrowserNotices?
    }

    // MARK: - Variables

    private weak var core: CrestCore?
    /// The offers still showing. Each has a key of its own, because a page in
    /// a window behind makes its offer in the window the person looks at.
    private var shown: [UUID: Posted] = [:]

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
        core.follow(ProtectedMediaOffered.self, owner: self) { [weak self] in self?.offered($0) }
    }

    // MARK: - Actions - Offers

    /// Names the site, because the page that asked may not be the one on screen.
    private func offered(_ offer: ProtectedMediaOffered) {
        let engine = String(localized: offer.engine.title)
        let message = String(localized: "Protected video on \(offer.origin.host) needs \(engine)")
        let id = UUID()
        let action = BrowserNoticeAction(title: String(localized: "Open in \(engine)")) { [weak self] in
            self?.take(offer, posted: id)
        }
        let notice = BrowserNotice(message: message, systemImage: "play.rectangle", action: action)
        let notices = BrowserNoticeCenter.shared.post(notice, for: offer.windowID)
        shown = shown.filter { $0.value.notices?.shown == $0.value.notice }
        shown[id] = Posted(notice: notice, notices: notices)
    }

    /// Moves the page, and puts away the notice `id` names, which offered it.
    private func take(_ offer: ProtectedMediaOffered, posted id: UUID) {
        if let posted = shown.removeValue(forKey: id) { posted.notices?.dismiss(posted.notice) }
        core?.open(offer.origin, in: offer.spaceID, on: offer.engine, moving: offer.pageID)
    }
}
