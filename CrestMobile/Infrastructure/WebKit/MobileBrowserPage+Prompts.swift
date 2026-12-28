import Foundation

/// The questions the core asks about the page, shown as alerts over the
/// window, with the person's answers sent back to the core.
extension MobileBrowserPage: BrowserPromptPresenting {
    // MARK: - Actions - Prompts

    func ask(_ asked: ScriptDialogAsked, dismissal: BrowserPromptDismissal) {
        let question = asked.question
        let request = URLRequest(url: URL(string: question.sourceURL) ?? webView.url ?? URL(fileURLWithPath: "/"))
        let corePage = corePage
        let promptID = asked.promptID
        let reply: @MainActor @Sendable (Bool, String?) -> Void = { accepted, text in
            corePage.answer(AnswerScriptDialog(promptID: promptID, accepted: accepted, text: text))
        }
        question.kind.present(
            question, request: request, display: corePage.scriptDialogDisplay(for: promptID),
            dismissal: dismissal, on: self, reply: reply)
    }

    func presentHTTPAuthenticationPrompt(
        _ prompt: BrowserHTTPAuthenticationPrompt,
        dismissal: BrowserPromptDismissal
    ) async -> BrowserHTTPAuthenticationPromptResponse? {
        await dialogPresenter.presentHTTPAuthentication(
            prompt: prompt, spaceName: spaceName, dismissal: dismissal)
    }
}

/// Each kind of script dialog, shown as an alert over the window.
extension MobileBrowserPage: BrowserScriptDialogPresenting {
    func presentAlert(
        _ question: ScriptDialogQuestion, request: URLRequest, display: PromptDisplay?,
        dismissal: BrowserPromptDismissal, reply: @escaping Reply
    ) {
        dialogPresenter.presentAlert(
            message: question.message, request: request, display: display, dismissal: dismissal
        ) {
            reply(true, nil)
        }
    }

    func presentConfirm(
        _ question: ScriptDialogQuestion, request: URLRequest, display: PromptDisplay?,
        dismissal: BrowserPromptDismissal, reply: @escaping Reply
    ) {
        dialogPresenter.presentConfirmation(
            message: question.message, request: request, display: display, dismissal: dismissal
        ) {
            reply($0, nil)
        }
    }

    func presentPrompt(
        _ question: ScriptDialogQuestion, request: URLRequest, display: PromptDisplay?,
        dismissal: BrowserPromptDismissal, reply: @escaping Reply
    ) {
        dialogPresenter.presentPrompt(
            message: question.message, defaultText: question.defaultText, request: request, display: display,
            dismissal: dismissal
        ) { answer in
            reply(answer != nil, answer)
        }
    }

    func presentBeforeUnload(
        _ question: ScriptDialogQuestion, request: URLRequest, display: PromptDisplay?,
        dismissal: BrowserPromptDismissal, reply: @escaping Reply
    ) {
        dialogPresenter.presentBeforeUnload(request: request, display: display, dismissal: dismissal) {
            reply($0, nil)
        }
    }
}
