import Foundation

/// What settings says about a saved password. None of it needs a Keychain.
extension CredentialDescriptor {
    // MARK: - Actions - Settings

    /// Everything a reader needs before deleting: whose password, for which site,
    /// under which authentication scope, out of which Space — and whether the delete
    /// reaches past this device.
    func deletionMessage(spaceName: String) -> String {
        let site = scope.settingsLabel.map { "\(origin.description) (\($0))" } ?? origin.description
        guard isSynchronizable else {
            return String(
                localized: "Delete \(username)’s password for \(site) from \(spaceName)? This cannot be undone.")
        }
        return String(
            localized:
                "Delete \(username)’s password for \(site) from \(spaceName)? This also removes synchronized copies from Crest’s iCloud Keychain item. This cannot be undone."
        )
    }
}
