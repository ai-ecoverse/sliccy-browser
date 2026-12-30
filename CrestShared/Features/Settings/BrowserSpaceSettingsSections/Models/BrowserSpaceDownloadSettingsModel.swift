import Observation
import SwiftUI

/// One Space's download folder, and what changing it did. Until the person
/// picks a folder, files go to the platform's own, which each shell names
/// beside its folder picker. ``BrowserSpaceDownloadsSection`` draws whatever
/// the shell's `settings` hands back, which is the only thing the shared pane
/// knows about downloads.
@Observable
@MainActor
final class BrowserSpaceDownloadSettingsModel {
    // MARK: - Variables

    /// The folder the person chose, or nil while files go to the platform's own.
    private(set) var chosenDirectoryName: String?
    private(set) var errorMessage: String?
    private(set) var asksWhereToSave = false

    /// The Space the section last showed, whose error another Space's section
    /// does not show.
    @ObservationIgnored private var shownSpaceID: UUID?
    @ObservationIgnored private let preferences: BrowserPlatformDownloadPreferences

    // MARK: - Initializers

    init(preferences: BrowserPlatformDownloadPreferences = .shared) {
        self.preferences = preferences
    }

    // MARK: - Actions - Settings

    func refresh(for spaceID: UUID) {
        if spaceID != shownSpaceID {
            shownSpaceID = spaceID
            errorMessage = nil
        }
        asksWhereToSave = preferences.asksWhereToSave(for: spaceID)
        chosenDirectoryName = preferences.directoryDisplayName(for: spaceID)
    }

    // MARK: - Mutators

    func setAsksWhereToSave(_ enabled: Bool, for spaceID: UUID) {
        asksWhereToSave = enabled
        preferences.setAsksWhereToSave(enabled, for: spaceID)
    }

    /// Keeps the folder a picker opened for the Space it was chosen for,
    /// which the section may no longer show by then.
    func keepDirectory(_ url: URL, for spaceID: UUID) {
        let isShown = spaceID == shownSpaceID
        do {
            try preferences.rememberDirectory(url, for: spaceID)
            if isShown { errorMessage = nil }
        } catch {
            if isShown { errorMessage = String(localized: "Crest couldn’t keep access to this folder.") }
        }
        if isShown { refresh(for: spaceID) }
    }

    func resetDirectory(for spaceID: UUID) {
        preferences.clearDirectory(for: spaceID)
        errorMessage = nil
        refresh(for: spaceID)
    }
}
