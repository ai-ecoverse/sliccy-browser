import Foundation

/// The names this app keeps its data under where the system gives it one
/// container by its bundle identifier: its settings, the files beside its
/// storage directory, and WebKit's stores.
///
/// Sliccy Browser for Mac has the bundle identifier of the iPad app, which
/// also runs on a Mac and may have left its data in that container. The Mac
/// app's names differ from the iPad app's, so neither reads, overwrites or
/// deletes what the other keeps. Both also reach one keychain access group,
/// where they share passwords and nothing else. Everywhere else they are the
/// plain names.
enum ProductContainer {
    // MARK: - Static Variables

    /// Where the app keeps files outside its storage directory.
    static var files: URL {
        #if SLICCY && os(macOS)
            URL.applicationSupportDirectory.appendingPathComponent(
                ProductIdentity.storageDirectoryName, isDirectory: true)
        #else
            URL.applicationSupportDirectory
        #endif
    }

    /// The settings an older version of this app may have left, which a first
    /// launch takes over: the app's own. Sliccy Browser for Mac has no older
    /// version, so what lies there is the iPad app's. It gets a suite nothing
    /// writes to, and takes over nothing.
    static var olderSettings: UserDefaults {
        #if SLICCY && os(macOS)
            guard let nothing = UserDefaults(suiteName: "mac.no-older-version") else {
                preconditionFailure("The settings suite has a name the system refuses.")
            }
            return nothing
        #else
            return .standard
        #endif
    }

    // MARK: - Actions - Older versions

    /// The settings an older version of this app may have left in `suite`, or
    /// nil for the app that has none.
    static func olderSettings(in suite: String) -> UserDefaults? {
        #if SLICCY && os(macOS)
            nil
        #else
            UserDefaults(suiteName: suite)
        #endif
    }

    // MARK: - Actions - Names

    /// What the setting `key` is kept as.
    static func setting(_ key: String) -> String {
        #if SLICCY && os(macOS)
            "mac.\(key)"
        #else
            key
        #endif
    }

    /// What the keychain item `name`, which never leaves this device, is kept
    /// as.
    static func deviceKeychainItem(_ name: String) -> String {
        #if SLICCY && os(macOS)
            "mac.\(name)"
        #else
            name
        #endif
    }

    /// The identifier of the website data store of the profile `profileID`,
    /// which iCloud gives the same identity on every device.
    static func websiteDataStore(forProfile profileID: UUID) -> UUID {
        #if SLICCY && os(macOS)
            UUID(
                name: Data(profileID.uuidString.lowercased().utf8),
                namespace: BrowserFixedIDs.sliccyMacWebsiteDataStores)
        #else
            profileID
        #endif
    }
}
