import Foundation

/// Performs what a sidebar card offers: a Now Playing card's on its page's
/// session, the software update card's on the updater. Showing a tab and
/// opening a release's page belong to the window the card stands in, so the
/// views do those.
@MainActor
struct BrowserSidebarWidgetActionPerformer: SidebarWidgetActionVisitor {
    // MARK: - Variables

    let media: BrowserMediaSessionStore
    let session: BrowserMediaSessionSnapshot?
    let updater: (any BrowserSidebarWidgetUpdater)?

    // MARK: - Actions - Now Playing

    func showTab() {}
    func hideNowPlaying() {
        if let session { media.dismissCard(of: session) }
    }
    func mute() { setMuted(true) }
    func unmute() { setMuted(false) }
    func play() { transport(.play) }
    func pause() { transport(.pause) }
    func previousTrack() { transport(.previousTrack) }
    func nextTrack() { transport(.nextTrack) }

    private func transport(_ action: MediaSessionAction) {
        if let session { media.perform(action, on: session) }
    }

    private func setMuted(_ muted: Bool) {
        if let session { media.setMuted(muted, session) }
    }

    // MARK: - Actions - Software update

    func openReleaseNotes() {}
    func viewRelease() {}
    func hideUpdate() { updater?.hide() }
    // Sparkle keeps the skip against the exact build, so a newer one is
    // offered again without Crest keeping a list of its own.
    func skipUpdate() { updater?.skipUpdate() }
    func downloadUpdate() { updater?.installUpdate() }
    func dismissUpdate() { updater?.acknowledge() }
    func declineAutomaticChecks() { updater?.chooseAutomaticChecks(false) }
    func checkAutomatically() { updater?.chooseAutomaticChecks(true) }
    func cancelUpdate() { updater?.cancelCurrentOperation() }
    func restartToUpdate() { updater?.installAndRelaunchNow() }
    func retryInstallation() { updater?.retryApplicationTermination() }
}
