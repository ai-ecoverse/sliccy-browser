import Foundation

/// Says a download finished when the core announces it.
@MainActor
final class BrowserDownloadNotices {
    // MARK: - Variables

    private weak var core: CrestCore?
    private weak var access: BrowserSpaceAccessController?
    /// Opens a finished download where the platform shows files, which a
    /// notice offers as Open; nil offers none.
    var open: (@MainActor (DownloadState) -> Void)?

    // MARK: - Initializers

    init(core: CrestCore, access: BrowserSpaceAccessController) {
        self.core = core
        self.access = access
        core.follow(PlatformActionRequested.self, owner: self) { [weak self] in
            guard case .announceFinishedDownload(let finished) = $0.action, let self,
                let download = self.core?.state.downloads.first(where: { $0.id == finished.downloadID })
            else { return }
            announce(download, offersOpen: finished.offersOpen)
        }
    }

    // MARK: - Actions - Downloads

    /// Says `download` finished, with Open when `offersOpen` and the platform
    /// shows files.
    private func announce(_ download: DownloadState, offersOpen: Bool) {
        let opening = (offersOpen ? open : nil).map { open in
            { @MainActor [weak self] in
                // A Space locked since the notice showed keeps its file.
                guard let self, let access = self.access,
                    self.spaces(for: download).allSatisfy({ !access.isLocked($0) })
                else { return }
                open(download)
            }
        }
        BrowserNoticeCenter.shared.post(.downloadFinished(download.filename, open: opening))
    }

    /// Every non-private Space browsing with the download's profile.
    private func spaces(for download: DownloadState) -> [SpaceModel] {
        core?.state.workspaces.values.filter { !$0.kind.isPrivate }.flatMap { $0.spaces.models }.filter {
            $0.profileID == download.profileID
        } ?? []
    }
}
