import AppKit
import Foundation

/// The questions the core asks about the page, shown as sheets on its window
/// whichever engine hosts it.
extension BrowserPage: BrowserPromptPresenting {
    // MARK: - Actions - Prompts

    func ask(_ asked: ScriptDialogAsked, dismissal: BrowserPromptDismissal) {
        let promptID = asked.promptID
        scriptDialog = asked
        // Whoever answers, the person or an agent, the core settles the
        // question and its sheet closes.
        dismissal.attach { [weak self] in
            if self?.scriptDialog?.promptID == promptID { self?.scriptDialog = nil }
        }
        corePage.questions?.show(promptID, on: self)
    }

    /// Whether the system lets Crest use the person's location for the
    /// page's sites, asking them when it has not decided: through WebKit's
    /// location bridge when the page has one, else the system's own service.
    func systemAuthorizesLocation() async -> Bool {
        if let coordinator = webKitAdapter?.geolocationCoordinator { return await coordinator.systemAuthorizes() }
        let dialogs = dialogPresenter
        return await BrowserGeolocationSystemService().systemAuthorizes {
            await dialogs.recoverGeolocationSystemAuthorization()
        }
    }
}

extension BrowserPage: BrowserQuestionPlace {
    /// The page's own window while the person can see it, so not one that is
    /// hidden or minimized.
    var questionWindow: NSWindow? {
        guard let window = nativeView.window, window.isVisible, !window.isMiniaturized else { return nil }
        return window
    }
}
