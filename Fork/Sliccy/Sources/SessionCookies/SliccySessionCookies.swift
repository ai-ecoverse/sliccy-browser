#if SLICCY
    import Foundation
    import WebKit

    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    /// Keeps the session cookies of every profile on disk, so a site that
    /// signs people in with one still knows them when the app opens again with
    /// their tabs. WebKit forgets these cookies as it quits. They stay on this
    /// device, one sealed file for each profile, beside the session file but
    /// out of its backups. Private profiles live in stores in memory, which
    /// never come here.
    @MainActor
    final class SliccySessionCookies: WebKitSessionCookieKeeping {
        // MARK: - Static Variables

        /// The notifications after which the system may end the app.
        private static var endings: [Notification.Name] {
            #if os(macOS)
                [NSApplication.willTerminateNotification]
            #else
                [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification]
            #endif
        }

        // MARK: - Variables

        private let directory: URL
        private let keychain: any SecurityCredentialKeychainClient
        private let storeID: (UUID) -> UUID
        private var jars: [UUID: SliccySessionCookieJar] = [:]

        // MARK: - Initializers

        /// Keeps cookies in `directory`, each profile's under the identifier
        /// of its website data store.
        init(
            directory: URL, keychain: any SecurityCredentialKeychainClient = SystemSecurityCredentialKeychainClient(),
            storeID: @escaping (UUID) -> UUID
        ) {
            self.directory = directory
            self.keychain = keychain
            self.storeID = storeID
            for ending in Self.endings {
                NotificationCenter.default.addObserver(self, selector: #selector(flush), name: ending, object: nil)
            }
        }

        /// Nil for a launch that keeps nothing on disk.
        convenience init?(for launch: BrowserLaunchEnvironment) {
            guard !launch.usesEphemeralProfileStorage, let session = try? BrowserStore.sessionDirectory(for: launch)
            else { return nil }
            self.init(directory: session.appendingPathComponent("SessionCookies", isDirectory: true)) {
                launch.websiteDataStoreIdentifier(forProfileID: $0)
            }
        }

        // MARK: - Actions - Launch

        /// Has `binding` keep the cookies of the profiles it opens from here on,
        /// before `browser`, just opened, shows its first page.
        static func keep(
            for binding: WebKitEngineBinding, opening browser: BrowserStore, in launch: BrowserLaunchEnvironment
        ) {
            guard let cookies = SliccySessionCookies(for: launch) else { return }
            cookies.keepOnly(
                profiles: Set(browser.spaceModels.filter { !$0.tabs.values.isEmpty }.map(\.profileID)))
            binding.sessionCookies = cookies
        }

        /// Forgets the cookies of every other profile. `profiles` are those
        /// with tabs, which their cookies come back with.
        func keepOnly(profiles: Set<UUID>) {
            let kept = Set(profiles.map(storeID))
            let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            for id in files.compactMap(UUID.init(uuidString:)) where !kept.contains(id) {
                SliccySessionCookieFile(storeID: id, directory: directory, keychain: keychain).deleteWithKey()
            }
        }

        // MARK: - Actions - Keeping

        func storeOpened(_ store: WKWebsiteDataStore, forProfile profileID: UUID) {
            guard store.isPersistent, jars[profileID] == nil else { return }
            jars[profileID] = SliccySessionCookieJar(file: file(of: profileID), store: SliccyWebKitCookieStore(store))
        }

        func keepsCookies(forProfile profileID: UUID) -> Bool {
            file(of: profileID).exists
        }

        func whenRestored(forProfile profileID: UUID, _ load: @escaping @MainActor () -> Void) {
            guard let jar = jars[profileID] else { return load() }
            jar.whenRestored(load)
        }

        func clearing<Answer>(profile profileID: UUID, _ clear: @MainActor () async -> Answer) async -> Answer {
            guard let jar = jars[profileID] else {
                file(of: profileID).delete()
                return await clear()
            }
            return await jar.clearing(clear)
        }

        func forget(profile profileID: UUID) {
            guard let jar = jars.removeValue(forKey: profileID) else { return file(of: profileID).deleteWithKey() }
            jar.erase()
        }

        @objc private func flush() {
            for jar in jars.values { jar.flush() }
        }

        private func file(of profileID: UUID) -> SliccySessionCookieFile {
            SliccySessionCookieFile(storeID: storeID(profileID), directory: directory, keychain: keychain)
        }
    }
#endif
