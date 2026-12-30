import Foundation

/// Answers where the file of each download goes, whichever engine runs it.
/// `BrowserQuestionLine` asks whether to go on with one the core or its engine
/// judged dangerous. One follows each core, or one each browsing mode whose
/// Spaces it claims.
@MainActor
final class BrowserDownloadPrompts {
    // MARK: - Variables

    private(set) weak var core: CrestCore?
    /// Whether this answers for the Space a question names, or for a
    /// question that names none.
    private let claims: @MainActor (UUID?) -> Bool
    private let resolveDestination: BrowserDownloadCenter.DownloadDestinationChooser
    /// The folder access each download writing into a chosen folder holds
    /// until it ends.
    var downloadFolders: [UUID: URL] = [:]

    // MARK: - Initializers

    /// Chooses the place of each file `core` asks about for the Spaces it
    /// `claims`, with `resolveDestination`.
    init(
        core: CrestCore,
        claims: @escaping @MainActor (UUID?) -> Bool = { _ in true },
        resolveDestination: @escaping BrowserDownloadCenter.DownloadDestinationChooser = {
            await BrowserPlatformDownloadDirectory.resolve(suggestedFilename: $0, spaceID: $1, forcesPrompt: $2)
        }
    ) {
        self.core = core
        self.claims = claims
        self.resolveDestination = resolveDestination
        core.showQuestions()
        core.followPrompts(self)
        core.follow(DownloadUpdated.self, owner: self) { [weak self] updated in
            let download = updated.row.download
            guard !download.phase.isLive else { return }
            self?.downloadFolders.removeValue(forKey: download.id)?.stopAccessingSecurityScopedResource()
        }
    }

    // MARK: - Actions - Prompts

    /// Where a download's file goes: the Space's download folder, or where
    /// the person chooses when the Space or the engine asks for that.
    private func choose(_ asked: DownloadDestinationAsked) {
        Task { @MainActor [weak self, resolveDestination] in
            let resolution = await resolveDestination(asked.suggestedFilename, asked.spaceID, asked.forcesPrompt)
            guard let self else { return resolution.abandon() }
            resolution.answer(asked, for: self)
        }
    }

    /// Sends the person's answer to a question the core asked. An answer to a
    /// question that no longer waits changes nothing.
    func answer(_ intent: some PromptIntent) {
        _ = try? core?.send(intent)
    }
}

/// Chooses where a file goes once the core asks.
extension BrowserDownloadPrompts: CorePromptHost {
    /// The engine hosting the page shows its dialogs.
    func ask(_ asked: ScriptDialogAsked) {}

    /// The engine hosting the page shows its sign-in.
    func ask(_ asked: AuthenticationAsked) {}

    /// The engine hosting the page shows its permission request.
    func ask(_ asked: PermissionAsked) {}

    /// The Chromium engine reviews extension installs.
    func ask(_ asked: ExtensionInstallAsked) {}

    /// The question line asks about downloads in progress.
    func ask(_ asked: QuitWithDownloadsAsked) {}

    func ask(_ asked: DownloadDestinationAsked) {
        guard claims(asked.spaceID) else { return }
        choose(asked)
    }

    /// The question line asks whether a download may go ahead.
    func ask(_ asked: DownloadApprovalAsked) {}

    func dismiss(_ settled: PromptSettled) {}
}

extension PromptLabel {
    /// Inserts the displayed arguments into the core's localized template.
    func formatted(_ arguments: String...) -> String {
        text.filled(with: arguments)
    }
}
