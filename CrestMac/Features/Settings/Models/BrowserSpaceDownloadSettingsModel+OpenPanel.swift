import AppKit
import SwiftUI

/// The Mac's side of a Space's download folder: the Downloads folder until the
/// person picks another in an open panel, and the choice to ask each time.
extension BrowserSpaceDownloadSettingsModel {
    // MARK: - Actions - Settings

    /// The section's whole input for one Space, rebuilt as the Space changes.
    func settings(for space: SpaceModel) -> BrowserSpaceDownloadSettings {
        BrowserSpaceDownloadSettings(
            asksWhereToSave: Binding { [self] in
                asksWhereToSave
            } set: { [self] enabled in
                setAsksWhereToSave(enabled, for: space.id)
            },
            directoryName: chosenDirectoryName ?? String(localized: "Downloads"),
            usesCustomDirectory: chosenDirectoryName != nil,
            errorMessage: errorMessage,
            chooseDirectory: { [self] in chooseDirectory(for: space) },
            resetDirectory: { [self] in resetDirectory(for: space.id) }
        )
    }

    private func chooseDirectory(for space: SpaceModel) {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Download Folder for \(space.settings.name)")
        panel.prompt = String(localized: "Choose")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.resolvesAliases = true

        Task { @MainActor in
            let response = await withCheckedContinuation { continuation in
                panel.begin { continuation.resume(returning: $0) }
            }
            guard response == .OK, let directory = panel.url else { return }
            keepDirectory(directory, for: space.id)
        }
    }
}
