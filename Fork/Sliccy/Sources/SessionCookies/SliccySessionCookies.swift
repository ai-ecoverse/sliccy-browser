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

        private static let directoryName = "SessionCookies"
        /// The app's own, while it keeps any.
        private static weak var running: SliccySessionCookies?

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
            #if os(macOS)
                let ending = NSApplication.willTerminateNotification
            #else
                let ending = UIApplication.willTerminateNotification
                NotificationCenter.default.addObserver(
                    self, selector: #selector(flushInBackground), name: UIApplication.didEnterBackgroundNotification,
                    object: nil)
            #endif
            NotificationCenter.default.addObserver(self, selector: #selector(flushNow), name: ending, object: nil)
        }

        /// Nil for a launch that keeps nothing on disk.
        convenience init?(for launch: BrowserLaunchEnvironment) {
            guard !launch.usesEphemeralProfileStorage,
                let session = try? BrowserLaunchLibrary(launchEnvironment: launch).directory()
            else { return nil }
            self.init(directory: session.appendingPathComponent(Self.directoryName, isDirectory: true)) {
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
            running = cookies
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

        // MARK: - Actions - Ending

        /// Saves every profile's cookies as they are now, for as long as a quit
        /// waits for a save.
        static func flushBeforeQuit() async {
            guard let running else { return }
            await BrowserPersistenceFlush().run { await running.flush() }
        }

        private func flush() async {
            // Side by side, so one store that doesn't answer holds up no other.
            for flush in jars.values.map({ jar in Task { await jar.flush() } }) { await flush.value }
        }

        /// The system ends the app right after this, so there is no time to ask
        /// WebKit anything.
        @objc private func flushNow() {
            for jar in jars.values { jar.flushNow() }
        }

        #if !os(macOS)
            /// iOS may suspend the app from here on, and end it while it is.
            @objc private func flushInBackground() {
                let time = MobileBackgroundTask(named: "Save session cookies")
                Task {
                    await flush()
                    time.end()
                }
            }
        #endif

        // MARK: - Actions - Files

        private func file(of profileID: UUID) -> SliccySessionCookieFile {
            // The managed account's Space keeps its own in its own folder, which `keepOnly` never lists.
            let folder = ManagedSpaceFolder.shared.directory(named: Self.directoryName, forProfile: profileID)
            return SliccySessionCookieFile(
                storeID: storeID(profileID), directory: folder ?? directory, keychain: keychain)
        }
    }
#endif
