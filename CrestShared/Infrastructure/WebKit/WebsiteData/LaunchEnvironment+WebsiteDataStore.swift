import Foundation

/// Which persistent WebKit website data store each profile opens in a launch.
extension BrowserLaunchEnvironment {
    // MARK: - Actions - Website data

    /// The identifier of the persistent WebKit store `profileID` opens.
    ///
    /// Every launch except a named isolated one opens the profile's own store.
    /// A named isolated launch derives its store from its isolation ID and the
    /// profile ID. WebKit keeps identified stores per bundle, and a review that
    /// opens a copy of the installed session carries the installed profile IDs.
    /// Without this, a review signed as the installed app would share the
    /// person's cookies and site storage, and clearing site data or deleting a
    /// Space there would erase them. Relaunching with the same isolation ID
    /// finds the same stores again.
    func websiteDataStoreIdentifier(forProfileID profileID: UUID) -> UUID {
        guard requiresIsolation, let persistentIsolationID else {
            return ProductContainer.websiteDataStore(forProfile: profileID)
        }
        let isolation = UUID(
            name: Data(persistentIsolationID.utf8), namespace: BrowserFixedIDs.isolatedWebsiteDataStores)
        return UUID(name: Data(profileID.uuidString.lowercased().utf8), namespace: isolation)
    }
}
