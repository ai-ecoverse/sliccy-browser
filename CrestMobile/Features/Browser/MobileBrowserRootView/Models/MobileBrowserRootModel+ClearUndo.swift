import Foundation

// MARK: - Clear Undo

extension MobileBrowserRootModel {
    /// Offers to take back `offer` from the notice that reports it, for as
    /// long as that notice shows. Nothing here does it again.
    func offerUndo(_ offer: OfferClearUndo) {
        let notice = BrowserNotice.archived(offer) { [weak self] in self?.takeBack(offer) }
        offeredUndo = (offer.clearID, notice)
        pages.notices.show(notice)
    }

    /// Takes `offer` back once, however often its notice is tapped as it
    /// leaves: the core opens the tabs again where they stood, the window's
    /// pages follow the session and the notice goes. Refused, a notice says
    /// why in its place.
    private func takeBack(_ offer: OfferClearUndo) {
        guard let offered = offeredUndo, offered.clearID == offer.clearID else { return }
        offeredUndo = nil
        do {
            try browser.restoreClearedTabs(offer)
            pages.notices.dismiss(offered.notice)
        } catch {
            let reason = error.message ?? ClearedTabsGone(clearID: offer.clearID).message
            pages.notices.show(.failure(String(localized: reason)))
        }
    }
}
