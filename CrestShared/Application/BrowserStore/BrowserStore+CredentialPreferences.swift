import Foundation

/// What a Space lets its passwords do. The passwords themselves are
/// ``BrowserPasswords``' to read and save.
extension BrowserStore {
    // MARK: - Actions - Credential preferences

    /// Stops the Space offering to save passwords for `site`. Saving one on
    /// purpose, and filling, still work there.
    func neverSaveCredentials(for site: CredentialOrigin, in spaceID: UUID) {
        guard var preferences = spaceModel(spaceID)?.settings.credentialPreferences,
            !preferences.neverSavedSites.contains(site)
        else { return }
        preferences.neverSavedSites.append(site)
        updateCredentialPreferences(preferences, in: spaceID)
    }

    /// Lets the Space offer to save passwords for `site` again.
    func allowSavingCredentials(for site: CredentialOrigin, in spaceID: UUID) {
        guard var preferences = spaceModel(spaceID)?.settings.credentialPreferences,
            preferences.neverSavedSites.contains(site)
        else { return }
        preferences.neverSavedSites.removeAll { $0 == site }
        updateCredentialPreferences(preferences, in: spaceID)
    }

    func updateCredentialPreferences(
        _ preferences: CredentialPreferences,
        in spaceID: UUID
    ) {
        sendSpaceSettings(
            SetCredentialPreferences(
                workspaceID: profileSettingsBrowser.family.workspaceID, spaceID: spaceID, preferences: preferences))
    }

    func setCrestPasswordSynchronization(
        _ isSynchronizable: Bool,
        in spaceID: UUID
    ) async throws {
        // The vault write and its preference belong to the store that owns
        // the Space's credential settings, which may be a borrowed source.
        let owner = profileSettingsBrowser
        guard owner === self else {
            try await owner.setCrestPasswordSynchronization(isSynchronizable, in: spaceID)
            return
        }
        guard let space = spaceModel(spaceID) else { throw CredentialVaultError.missingSpace }
        guard space.settings.credentialPreferences.syncsCrestPasswordsWithICloud != isSynchronizable else {
            return
        }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)

        for vault in passwords.credentialSpaceIDs(of: spaceID) {
            try await passwords.credentialVault.setSynchronizable(isSynchronizable, in: vault)
        }
        guard let current = spaceModel(matching: assignment)?.settings.credentialPreferences else {
            throw CredentialVaultError.missingSpace
        }
        let preferences = CredentialPreferences(
            isEnabled: current.isEnabled, syncsCrestPasswordsWithICloud: isSynchronizable,
            alsoOffersSaveToSystemPasswords: current.alsoOffersSaveToSystemPasswords,
            neverSavedSites: current.neverSavedSites)
        // The native credential operation completed for this profile. Persist
        // its corresponding policy through the same session authority.
        let sent = SetCredentialPreferences(workspaceID: family.workspaceID, spaceID: spaceID, preferences: preferences)
        if !family.send(sent, from: self),
            spaceModel(spaceID)?.settings.credentialPreferences != preferences
        {
            throw CredentialVaultError.preferenceUpdateFailed
        }
    }
}
