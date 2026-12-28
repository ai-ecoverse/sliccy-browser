import Foundation
import WebKit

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

    /// Whether another app's data may lie beside this one's, so what this app
    /// didn't put there stays as it is.
    static let isShared: Bool = {
        #if SLICCY && os(macOS)
            true
        #else
            false
        #endif
    }()

    /// Where the app keeps files outside its storage directory.
    static var files: URL {
        #if SLICCY && os(macOS)
            URL.applicationSupportDirectory.appendingPathComponent(
                ProductIdentity.storageDirectoryName, isDirectory: true)
        #else
            URL.applicationSupportDirectory
        #endif
    }

    /// The store of the content rule lists the app compiles, whose stale ones
    /// it deletes.
    @MainActor static var contentRuleLists: WKContentRuleListStore? {
        #if SLICCY && os(macOS)
            let folder = files.appendingPathComponent("ContentRuleLists", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return WKContentRuleListStore(url: folder)
        #else
            return .default()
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
