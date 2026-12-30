import Foundation

/// What the pages of every Apple app ask the person: a server's sign-in, a
/// site's permission request, and whether to send a form again.
extension BrowserPlatformPage {
    // MARK: - Actions - Prompts

    func ask(_ asked: AuthenticationAsked, dismissal: BrowserPromptDismissal) {
        let corePage = corePage
        let promptID = asked.promptID
        guard let challenge = BrowserAuthenticationChallenge(asked.question) else {
            corePage.answer(AnswerAuthentication(promptID: promptID, credential: nil))
            return
        }
        let session = httpAuthenticationSession
        Task { @MainActor [weak self] in
            let decision = await session.response(to: challenge) { prompt in
                await self?.signIn(prompt, for: promptID, dismissal: dismissal)
            }
            corePage.answer(AnswerAuthentication(promptID: promptID, credential: decision.credential))
        }
    }

    /// Asks for the sign-in the core's question `promptID` waits for, in that
    /// question's turn. Nil when the person cancels or it no longer waits.
    private func signIn(
        _ prompt: BrowserHTTPAuthenticationPrompt, for promptID: UUID, dismissal: BrowserPromptDismissal
    ) async -> BrowserHTTPAuthenticationPromptResponse? {
        guard let questions = corePage.questions else { return nil }
        return await withCheckedContinuation { continuation in
            let question = BrowserQuestion(prompt, spaceName: spaceName) { continuation.resume(returning: $0) }
            questions.ask(question, for: promptID, on: self, dismissal: dismissal) {
                continuation.resume(returning: nil)
            }
        }
    }

    func ask(
        _ prompt: FormResubmissionPrompt, dismissal: BrowserPromptDismissal, reply: @escaping @MainActor (Bool) -> Void
    ) {
        corePage.questions?.ask(BrowserQuestion(prompt, answer: reply), on: self, dismissal: dismissal)
    }

    /// Asks whether the page may open `destination` in another app.
    func askToOpen(
        _ destination: URL, from origin: SiteOrigin, dismissal: BrowserPromptDismissal
    ) async -> ExternalApplicationChoice {
        guard let question = corePage.externalApplicationQuestion(destination, from: origin, in: spaceName) else {
            return .cancel
        }
        return await choose(question, dismissal: dismissal)
    }

    /// Asks `prompt` over the page, which answers Cancel when it closes.
    func choose(
        _ prompt: ExternalApplicationPrompt, dismissal: BrowserPromptDismissal
    ) async -> ExternalApplicationChoice {
        guard let questions = corePage.questions else { return .cancel }
        return await withCheckedContinuation { continuation in
            let question = BrowserQuestion(prompt) { continuation.resume(returning: $0) }
            questions.ask(question, on: self, dismissal: dismissal) { continuation.resume(returning: .cancel) }
        }
    }

    func ask(_ asked: PermissionAsked, dismissal: BrowserPromptDismissal) {
        let question = asked.question
        let corePage = corePage
        let promptID = asked.promptID
        let requests = sitePermissionRequests
        let spaceName = spaceName
        Task { @MainActor [weak self] in
            var response = await requests.response(
                to: question.permission, origin: question.origin, topLevelOrigin: question.topLevelOrigin,
                spaceName: spaceName, promptID: promptID, dismissal: dismissal)
            // An Allow the system then refuses saves nothing, so the site
            // cannot gain the capability silently once the system allows it.
            guard !dismissal.isDismissed else { return }
            if response.grants, await self?.systemConsent.consents(to: question.permission) != true {
                response = .denyOnce
            }
            guard !dismissal.isDismissed else { return }
            corePage.answer(
                AnswerPermission(promptID: promptID, grants: response.grants, remembers: response.savedDecision != nil))
        }
    }
}
