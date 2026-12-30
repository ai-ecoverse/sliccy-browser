import SwiftUI

/// The iPhone and iPad side of a Space's download folder: Crest's own folder
/// until the person picks another, such as the Downloads folder the Files app
/// shows. iOS lets Crest write elsewhere only once they pick it.
extension BrowserSpaceDownloadSettingsModel {
    // MARK: - Actions - Settings

    /// The section's whole input for `space`, whose folder picker shows where
    /// `presenter` shows things.
    func settings(for space: SpaceModel, over presenter: MobileBrowserDialogPresenter) -> BrowserSpaceDownloadSettings {
        BrowserSpaceDownloadSettings(
            asksWhereToSave: nil,
            directoryName: chosenDirectoryName ?? String(localized: "Crest"),
            usesCustomDirectory: chosenDirectoryName != nil,
            errorMessage: errorMessage,
            chooseDirectory: { [self] in chooseDirectory(for: space.id, over: presenter) },
            resetTitle: "Use Crest Folder",
            resetDirectory: { [self] in resetDirectory(for: space.id) })
    }

    /// Opens the Files picker for a folder.
    private func chooseDirectory(for spaceID: UUID, over presenter: MobileBrowserDialogPresenter) {
        let picker = MobileDownloadFolderPickerController { [weak self] url in
            guard let url else { return }
            self?.keepDirectory(url, for: spaceID)
        }
        presenter.present(picker, fallback: {})
    }
}
