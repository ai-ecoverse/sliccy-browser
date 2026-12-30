import UIKit

/// The questions the core asks about the page, shown over the window it is in.
extension MobileBrowserPage: BrowserPromptPresenting, BrowserQuestionPlace {
    var questionWindow: UIWindow? { dialogPresenter.window }

    func ask(_ asked: ScriptDialogAsked, dismissal: BrowserPromptDismissal) {
        corePage.questions?.show(asked.promptID, on: self)
    }
}
