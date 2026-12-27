import AppKit

// MARK: - Types

/// Open tabs cleared or archived together while the window's Undo holds them,
/// which takes that back once, from Edit › Undo or from the notice. The undo
/// action registered for it keeps it; the notice only refers to it.
@MainActor
private final class BrowserTabsClearUndo {
    let offer: OfferClearUndo
    var isTakenBack = false
    /// The notice that offers it, which goes once it is taken back.
    var notice: BrowserNotice?

    init(_ offer: OfferClearUndo) {
        self.offer = offer
    }
}

// MARK: - Clear Undo

extension BrowserRootModel {
    /// Offers to take back `offer` from this window's Edit › Undo, named for
    /// what archived the tabs, and from the notice that reports it.
    func offerUndo(_ offer: OfferClearUndo) {
        guard let undoManager = pages.presentationWindow?.undoManager else { return }
        let undo = BrowserTabsClearUndo(offer)
        register(undo, in: undoManager)
        let notice = BrowserNotice.archived(offer) { [weak self, weak undo, weak undoManager] in
            guard let self, let undo, let undoManager, !undo.isTakenBack else { return }
            undoManager.removeAllActions(withTarget: undo)
            self.takeBack(undo, in: undoManager)
        }
        undo.notice = notice
        chrome.showNotice(notice)
    }

    /// Offers `undo` as this window's Undo, whose action keeps it until it
    /// runs or the undo manager lets it go.
    private func register(_ undo: BrowserTabsClearUndo, in undoManager: UndoManager) {
        undoManager.registerUndo(withTarget: undo) { [weak self, weak undoManager, undo] _ in
            guard let undoManager else { return }
            self?.takeBack(undo, in: undoManager)
        }
        undoManager.setActionName(undo.offer.actionName)
        (pages.presentationWindow as? BrowserMacWindow)?.undoLeadsPage = true
    }

    /// Takes `undo`'s clearing back once: the core opens its tabs again where
    /// they stood, the window shows its pages and the notice goes. Undone
    /// from Edit › Undo, Redo archives them again, unless a saved folder came
    /// back with them, whose tabs are others now. Refused, the notice says
    /// why, and a refusal that may pass, such as a failed save, leaves Undo
    /// to try again.
    private func takeBack(_ undo: BrowserTabsClearUndo, in undoManager: UndoManager) {
        guard !undo.isTakenBack else { return }
        let canArchiveAgain: Bool
        do {
            canArchiveAgain = try browser.restoreClearedTabs(undo.offer)
        } catch {
            let gone = error.clearedTabsGone != nil
            undo.isTakenBack = gone
            let reason = error.message ?? ClearedTabsGone(clearID: undo.offer.clearID).message
            chrome.showNotice(.failure(String(localized: reason)))
            // Registered while undoing, Undo would land on the redo stack.
            if !gone {
                DispatchQueue.main.async { [weak self, weak undoManager] in
                    guard let self, let undoManager else { return }
                    self.register(undo, in: undoManager)
                }
            }
            return
        }
        undo.isTakenBack = true
        if let notice = undo.notice { chrome.notices.dismiss(notice) }
        undo.notice = nil
        pages.reconcile()
        pages.select()
        guard canArchiveAgain, undoManager.isUndoing else { return }
        let offer = undo.offer
        undoManager.registerUndo(withTarget: self) { model in
            model.browser.clearAgain(offer, accessController: model.spaceAccess)
        }
        undoManager.setActionName(offer.actionName)
        (pages.presentationWindow as? BrowserMacWindow)?.undoLeadsPage = true
    }
}
