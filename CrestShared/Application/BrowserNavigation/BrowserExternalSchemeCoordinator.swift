import Foundation

/// Hands an external-scheme navigation to the operating system, after consent.
/// Platform-neutral: the page that owns it supplies both the prompt and the one
/// call that actually opens a URL.
@MainActor
final class BrowserExternalSchemeCoordinator {
    typealias Prompt =
        @MainActor (
            SiteOrigin,
            URL,
            String,
            BrowserPromptDismissal
        ) async -> BrowserExternalSchemePromptResponse

    private let spaceID: UUID
    private let spaceName: String
    private let permissionCenter: BrowserSitePermissionCenter
    /// Whether the page can ask the person something now.
    private let canAsk: () -> Bool
    private let prompt: Prompt
    private let opensExternalURL: (URL) -> Void
    /// How to close each question that still waits on the person.
    private var dismissals: [UUID: BrowserPromptDismissal] = [:]
    /// Where the page's document last committed.
    private var committedURL: URL?

    init(
        spaceID: UUID,
        spaceName: String,
        permissionCenter: BrowserSitePermissionCenter,
        canAsk: @escaping () -> Bool,
        prompt: @escaping Prompt,
        opensExternalURL: @escaping (URL) -> Void
    ) {
        self.spaceID = spaceID
        self.spaceName = spaceName
        self.permissionCenter = permissionCenter
        self.canAsk = canAsk
        self.prompt = prompt
        self.opensExternalURL = opensExternalURL
    }

    /// Starts the hand-off. WebKit cannot wait for a prompt, so the caller has
    /// already cancelled the navigation and this returns immediately.
    func handOff(
        destinationURL: URL,
        trigger: BrowserPopupTrigger,
        origin: SiteOrigin?
    ) {
        Task { [weak self] in
            await self?.resolve(
                destinationURL: destinationURL,
                trigger: trigger,
                origin: origin
            )
        }
    }

    /// The hand-off itself, awaited. Split out so the consent rules can be
    /// exercised without a live prompt.
    func resolve(
        destinationURL: URL,
        trigger: BrowserPopupTrigger,
        origin: SiteOrigin?
    ) async {
        // Without an origin there is nothing to attribute or remember a choice
        // against, so the safe answer is to do nothing at all.
        guard let origin,
            let scheme = destinationURL.scheme?.lowercased(),
            !scheme.isEmpty, canAsk()
        else { return }

        // A hand-off launches another application, so an unapproved request
        // always pauses at Crest's prompt, whether or not a click started it.
        let decision = permissionCenter.decision(
            for: .externalApplications, origin: origin, detail: scheme, in: spaceID)
        var response = BrowserExternalSchemePromptResponse.answering(decision.verdict)
        if response == nil { response = await ask(origin, destinationURL) }
        // The page can stop asking while the question waits.
        guard let response, canAsk() else { return }
        if response.remembers {
            permissionCenter.setDecision(
                .grantPersistently,
                for: .externalApplications,
                origin: origin,
                detail: scheme,
                in: spaceID
            )
        }
        if response.opens { opensExternalURL(destinationURL) }
    }

    /// Asks the person, or answers nil once the question was withdrawn.
    private func ask(_ origin: SiteOrigin, _ destinationURL: URL) async -> BrowserExternalSchemePromptResponse? {
        let id = UUID()
        let dismissal = BrowserPromptDismissal()
        dismissals[id] = dismissal
        defer { dismissals[id] = nil }
        let response = await prompt(origin, destinationURL, spaceName, dismissal)
        return dismissal.isDismissed ? nil : response
    }

    /// The page committed a document at `url`. A question stays while the page
    /// moves within the site that asked it, and closes when it leaves.
    func pageCommitted(at url: URL?) {
        let previous = committedURL
        committedURL = url
        guard !dismissals.isEmpty else { return }
        if let previous, let url,
            (try? CrestCore.answer(StaysOnSite(from: previous.absoluteString, to: url.absoluteString))) == true
        {
            return
        }
        withdrawQuestions()
    }

    /// Closes every question that still waits, unanswered, as its page goes.
    func withdrawQuestions() {
        for dismissal in dismissals.values { dismissal.dismiss() }
    }
}
