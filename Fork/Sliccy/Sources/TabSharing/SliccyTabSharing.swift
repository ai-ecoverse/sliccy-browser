#if SLICCY
    import CloudKit
    import Foundation
    import Observation
    import SwiftUI

    #if os(macOS)
        import AppKit
        import SystemConfiguration
    #else
        import UIKit
    #endif

    /// Sliccy Browser's side of tab sharing with Sliccy on the Mac. It publishes
    /// the web tabs of every Space nobody locked, with addresses Super Copy
    /// cleaned, shows the tabs Sliccy shares from the SLICC instances on each
    /// Mac, and opens the tabs another device sends here. It runs only while
    /// the app is in front, on the Mac less often behind other apps too, and
    /// while the core syncs with the iCloud account signed in
    /// (`SliccySharingAuthorization`), and reads and writes only the
    /// `SliccyTabs` zone, never the records Crest syncs Spaces through.
    @MainActor
    @Observable
    final class SliccyTabSharing {
        // MARK: - Static Variables

        static let shared = SliccyTabSharing()
        static let deviceIDKey = "sliccy.tabs.deviceId"
        /// Republished at least this often while unchanged, so other devices
        /// see it is current.
        static let heartbeat: TimeInterval = 24 * 60 * 60
        /// How often it syncs while the app is in front.
        static let interval: Duration = .seconds(30)
        /// How long the Mac app, which keeps running behind others, goes
        /// without a sync there. Sliccy waits as long.
        static let backgroundInterval: TimeInterval = 5 * 60

        // MARK: - Variables

        /// Other devices' tabs, most recently updated first.
        private(set) var devices: [SliccySharedDevice] = []
        /// Why the last sync failed, or nil once one worked.
        private(set) var failure: String?
        /// The Macs whose SLICC tabs Sliccy shares.
        var macs: [SliccySharedDevice] { devices.filter(\.isMac) }
        /// The apps on a Mac a tab can be sent to.
        var receivers: [SliccyTabReceiver] {
            #if os(macOS)
                SliccyTabReceiver.all(among: devices, thisMac: deviceName)
            #else
                SliccyTabReceiver.all(among: devices)
            #endif
        }

        @ObservationIgnored let deviceID: String
        @ObservationIgnored private var deviceName: String
        @ObservationIgnored private var browser: BrowserStore?
        /// The window the person last brought to the front, whose Space a tab
        /// sent here opens in.
        @ObservationIgnored private weak var activeWindow: BrowserStore?
        @ObservationIgnored private var database: (any SliccySharedTabDatabase)?
        /// What the core's iCloud sync allows now.
        @ObservationIgnored private var authorization: () -> SliccySharingAuthorization = { .paused }
        @ObservationIgnored private var accountObservation: (any NSObjectProtocol)?
        @ObservationIgnored private var token: Data?
        @ObservationIgnored private var known: [String: SliccySharedDevice] = [:]
        /// Tabs sent here that haven't opened yet, which every sync tries again.
        @ObservationIgnored private var pending: [String: SliccySharedTabRequest] = [:]
        @ObservationIgnored private var delivered: Set<String> = []
        /// Requests that opened but whose deletion iCloud hasn't taken yet.
        @ObservationIgnored private var unacknowledged: Set<String> = []
        @ObservationIgnored private var published: (payload: SliccySharedDevicePayload, at: Date)?
        /// Whether this device's record is gone from iCloud while sync is off.
        @ObservationIgnored private var isWithdrawn = false
        @ObservationIgnored private var loop: Task<Void, Never>?
        @ObservationIgnored private var isSyncing = false
        /// Whether something asked for a sync while one ran, which runs again
        /// once it ends.
        @ObservationIgnored private var needsAnotherSync = false
        /// Counts the account changes this device saw. A sync started under
        /// one count keeps nothing it learned, and writes nothing, once the
        /// count moved on.
        @ObservationIgnored private(set) var accountGeneration = 0
        @ObservationIgnored private var isActive = true
        @ObservationIgnored private var lastSync = Date.distantPast
        @ObservationIgnored private var appObservations: [any NSObjectProtocol] = []

        private var platform: String {
            #if os(macOS)
                SliccySharedDevice.macBrowserPlatform
            #elseif os(visionOS)
                "visionos"
            #else
                "ios"
            #endif
        }

        // MARK: - Initializers

        init(deviceID: String? = nil, deviceName: String? = nil, defaults: UserDefaults = .standard) {
            // The iPad app may have kept its own in the same container.
            let key = ProductContainer.setting(Self.deviceIDKey)
            if let deviceID = deviceID.flatMap(SliccySharedTabCodec.identity) {
                self.deviceID = deviceID
            } else if let existing = defaults.string(forKey: key).flatMap(SliccySharedTabCodec.identity) {
                self.deviceID = existing
            } else {
                self.deviceID = UUID().uuidString.lowercased()
                defaults.set(self.deviceID, forKey: key)
            }
            #if os(macOS)
                self.deviceName = deviceName ?? "Mac"
            #else
                self.deviceName = deviceName ?? UIDevice.current.name
            #endif
        }

        // MARK: - Actions - Lifecycle

        /// Starts sharing over `browser`'s Spaces in the app's CloudKit
        /// container while `cloudSync` is on. An isolated launch, or a build
        /// without a container, shares nothing.
        func start(browser: BrowserStore, cloudSync: BrowserCloudSyncController) {
            guard loop == nil, !BrowserLaunchEnvironment.current.requiresIsolation,
                let container = cloudSync.containerIdentifier
            else { return }
            let core = browser.core
            // What this device knows of one account's zone means nothing in
            // another's, so it goes the moment the account changes.
            accountObservation = NotificationCenter.default.addObserver(
                forName: .CKAccountChanged, object: nil, queue: nil
            ) { [weak self] _ in
                Task { @MainActor in self?.accountDidChange() }
            }
            #if os(macOS)
                followApplication()
            #endif
            loop = Task { [weak self, weak cloudSync] in
                #if os(macOS)
                    // Sliccy names its record of this Mac exactly so, and only
                    // the name says that both are on one Mac.
                    let name = await Task.detached { SCDynamicStoreCopyComputerName(nil, nil) as String? }.value
                    if let name, !name.isEmpty { self?.deviceName = name }
                #endif
                self?.attach(
                    browser: browser, database: SliccyCloudKitTabDatabase(containerIdentifier: container),
                    authorization: { [weak cloudSync] in cloudSync.map { .of($0, core: core) } ?? .paused })
                self?.followSyncPreference()
                while !Task.isCancelled {
                    guard let self else { return }
                    if self.isDue { await self.sync() }
                    do { try await Task.sleep(for: Self.interval) } catch { return }
                }
            }
        }

        /// Whether the next turn of the loop syncs.
        private var isDue: Bool {
            #if os(macOS)
                isActive || Date().timeIntervalSince(lastSync) >= Self.backgroundInterval
            #else
                isActive
            #endif
        }

        #if os(macOS)
            /// Syncs when the app comes to the front, and publishes once more
            /// as it goes behind another.
            private func followApplication() {
                appObservations = [
                    (NSApplication.didBecomeActiveNotification, ScenePhase.active),
                    (NSApplication.didResignActiveNotification, ScenePhase.background),
                ].map { name, phase in
                    NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                        MainActor.assumeIsolated { self?.appPhaseDidChange(to: phase) }
                    }
                }
            }
        #endif

        /// Shares over `browser`'s Spaces through `database` as `authorization`
        /// allows, without syncing on its own.
        func attach(
            browser: BrowserStore, database: any SliccySharedTabDatabase,
            authorization: @escaping () -> SliccySharingAuthorization
        ) {
            self.browser = browser
            self.database = database
            self.authorization = authorization
        }

        /// The iCloud account changed: everything known of the last one's zone
        /// goes, and sharing waits until the core syncs with the new one.
        func accountDidChange() {
            accountGeneration += 1
            forgetZone()
            delivered = []
            unacknowledged = []
            isWithdrawn = false
        }

        /// Whether a sync started under `generation` may still store what it
        /// read and write to iCloud: the account hasn't changed since, and the
        /// core still syncs with it.
        private func mayContinue(_ generation: Int) -> Bool {
            generation == accountGeneration && authorization().sharesTabs
        }

        /// Syncs when the app comes to the front, and publishes once more as it
        /// leaves, so the Mac sees the tabs it had.
        func appPhaseDidChange(to phase: ScenePhase) {
            isActive = phase == .active
            guard loop != nil, phase != .inactive else { return }
            Task { await sync() }
        }

        /// The window a person brought to the front, where tabs sent here open.
        /// A private one never takes them, nor does a temporary one, whose tabs
        /// go when it closes.
        func windowDidBecomeActive(_ window: BrowserStore) {
            guard !window.isPrivateBrowsing, !window.isTemporaryWorkspace else { return }
            activeWindow = window
        }

        /// Syncs again whenever what the core's sync allows changes, so turning
        /// Sync with iCloud off takes this device's tabs out of iCloud at once,
        /// and settling an account change shares again without waiting.
        private func followSyncPreference() {
            withObservationTracking {
                _ = authorization()
            } onChange: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.followSyncPreference()
                    await self.sync()
                }
            }
        }

        func sync() async {
            guard let database else { return }
            guard !isSyncing else {
                needsAnotherSync = true
                return
            }
            isSyncing = true
            defer { isSyncing = false }
            lastSync = Date()
            repeat {
                needsAnotherSync = false
                await syncOnce(with: database)
            } while needsAnotherSync
        }

        /// One pass: fetch, deliver, publish. After every call to iCloud it
        /// checks again that the account and the core's sync still allow it,
        /// and stops there when they don't.
        private func syncOnce(with database: any SliccySharedTabDatabase) async {
            let generation = accountGeneration
            let allowed = authorization()
            guard allowed.sharesTabs else {
                // A pause within the account keeps what it knows, so a tab
                // already opened isn't opened again when sync recovers; only
                // its devices' tabs stop showing.
                devices = []
                if allowed.withdrawsRecord {
                    forgetZone()
                    await withdraw(from: database)
                }
                return
            }
            isWithdrawn = false
            guard await fetch(from: database, generation: generation), mayContinue(generation) else { return }
            await deliverPending(in: database, generation: generation)
            guard mayContinue(generation) else { return }
            await publish(to: database, generation: generation)
        }

        /// With sync off, nothing of this device's stays in or comes from
        /// iCloud: its record is deleted, once each launch, and what other
        /// devices shared is forgotten.
        private func withdraw(from database: any SliccySharedTabDatabase) async {
            guard !isWithdrawn else { return }
            do {
                try await database.delete(SliccySharedTabCodec.deviceRecordID(deviceID))
                isWithdrawn = true
            } catch {
                failure = Self.describe(error)
            }
        }

        /// Drops what this device read from or wrote to the account's zone:
        /// the change token, other devices' tabs, the tabs sent here still to
        /// open, and what it last published. Which tabs already opened here
        /// stays until the account changes, so none opens twice.
        private func forgetZone() {
            token = nil
            known = [:]
            devices = []
            pending = [:]
            published = nil
        }

        // MARK: - Actions - Sending

        /// Asks `device` to open `url`, in `group` there when given.
        @discardableResult
        func send(_ url: URL, title: String, to device: String, group: String? = nil) async -> Bool {
            guard let database, authorization().sharesTabs,
                let address = SliccySharedTabCodec.webAddress(url.absoluteString),
                let target = SliccySharedTabCodec.identity(device), target != deviceID
            else { return false }
            let request = SliccySharedTabRequest(
                id: UUID().uuidString.lowercased(), targetDevice: target, sourceDevice: deviceID, createdAt: Date(),
                payload: .init(
                    url: address, title: SliccySharedTabCodec.text(title, limit: SliccySharedTabCodec.maxTitleBytes),
                    group: group, from: deviceName))
            guard let record = try? SliccySharedTabCodec.requestRecord(request) else { return false }
            do {
                try await database.save(record)
                return true
            } catch {
                failure = Self.describe(error)
                return false
            }
        }

        // MARK: - Actions - Publishing

        /// The web tabs of every Space nobody locked or manages, one group each,
        /// with the addresses Super Copy cleans, as any address leaving the app is.
        private func groups(of browser: BrowserStore) -> [SliccySharedTabGroup] {
            (browser.workspaceModel?.spaces.models ?? []).filter(isShared).map { space in
                let selected = browser.selectedTabID(in: space.id)
                let tabs = space.tabs.models.filter { $0.surface == .webPage }.compactMap { tab -> SliccySharedTab? in
                    guard let address = tab.address, let cleaned = browser.core.linkToCopy(address).url else {
                        return nil
                    }
                    return SliccySharedTab(
                        id: tab.id.uuidString.lowercased(), url: cleaned.absoluteString, title: tab.shownTitle,
                        active: tab.id == selected ? true : nil)
                }
                return SliccySharedTabGroup(id: space.id.uuidString.lowercased(), name: space.settings.name, tabs: tabs)
            }
        }

        /// Whether `space` takes part in sharing: nobody locked it, and no
        /// organization manages it.
        private func isShared(_ space: SpaceModel) -> Bool {
            space.settings.accessPolicy == .open && !space.isManaged
        }

        private func publish(to database: any SliccySharedTabDatabase, generation: Int) async {
            guard let browser else { return }
            let now = Date()
            let payload = SliccySharedTabCodec.bounded(.init(name: deviceName, groups: groups(of: browser)))
            if let published, published.payload == payload, now.timeIntervalSince(published.at) < Self.heartbeat {
                return
            }
            guard
                let record = try? SliccySharedTabCodec.deviceRecord(
                    device: deviceID, platform: platform, modifiedAt: now, payload: payload)
            else { return }
            do {
                try await database.save(record)
                guard generation == accountGeneration else { return }
                published = (payload, now)
                failure = nil
            } catch {
                failure = Self.describe(error)
            }
        }

        // MARK: - Actions - Fetching

        /// Reads the zone's changes page by page, and answers whether it may go
        /// on. A page that fails keeps the token before it, so the next sync
        /// reads it again; a page that arrives after the account changed, or
        /// once the core stopped syncing with it, is dropped unread.
        private func fetch(from database: any SliccySharedTabDatabase, generation: Int) async -> Bool {
            var more = true
            var expired: [String] = []
            while more {
                do {
                    let changes = try await database.changes(since: token)
                    guard mayContinue(generation) else { return false }
                    for record in changes.records {
                        switch SliccySharedTabCodec.decode(record) {
                        case .device(let device) where device.id != deviceID: known[device.id] = device
                        case .request(let request): receive(request, expired: &expired)
                        default: break
                        }
                    }
                    for deletion in changes.deletions {
                        let name = deletion.recordName
                        if name.hasPrefix("device:") { known[String(name.dropFirst("device:".count))] = nil }
                        if name.hasPrefix("request:") { pending[String(name.dropFirst("request:".count))] = nil }
                    }
                    token = changes.token
                    more = changes.moreComing
                    failure = nil
                } catch let error as CKError where error.code == .changeTokenExpired {
                    guard mayContinue(generation) else { return false }
                    token = nil
                    known = [:]
                } catch let error as CKError where error.code == .zoneNotFound {
                    guard mayContinue(generation) else { return false }
                    // Nobody shared yet; the first publish makes the zone.
                    token = nil
                    known = [:]
                    more = false
                } catch {
                    guard mayContinue(generation) else { return false }
                    failure = Self.describe(error)
                    more = false
                }
            }
            let now = Date()
            devices = known.values.filter {
                let age = now.timeIntervalSince($0.modifiedAt)
                return age >= -SliccySharedTabCodec.clockSkew && age <= SliccySharedTabCodec.deviceLifetime
            }.sorted { $0.modifiedAt != $1.modifiedAt ? $0.modifiedAt > $1.modifiedAt : $0.id < $1.id }
            for id in expired {
                guard mayContinue(generation) else { return false }
                try? await database.delete(SliccySharedTabCodec.requestRecordID(id))
            }
            return true
        }

        /// Keeps a tab sent here to open. A request nobody took in time goes
        /// in `expired`, which any device deletes.
        private func receive(_ request: SliccySharedTabRequest, expired: inout [String]) {
            let age = Date().timeIntervalSince(request.createdAt)
            if age > SliccySharedTabCodec.requestLifetime {
                expired.append(request.id)
                return
            }
            guard request.targetDevice == deviceID, age >= -SliccySharedTabCodec.clockSkew,
                !delivered.contains(request.id)
            else { return }
            pending[request.id] = request
        }

        /// Opens each tab sent here, and deletes its request only once it
        /// opened. One that couldn't open, as while no Space can take it,
        /// waits for the next sync.
        private func deliverPending(in database: any SliccySharedTabDatabase, generation: Int) async {
            for request in pending.values.sorted(by: { $0.createdAt < $1.createdAt }) {
                guard mayContinue(generation) else { return }
                if Date().timeIntervalSince(request.createdAt) > SliccySharedTabCodec.requestLifetime {
                    pending[request.id] = nil
                    try? await database.delete(SliccySharedTabCodec.requestRecordID(request.id))
                    continue
                }
                guard open(request) else { continue }
                pending[request.id] = nil
                delivered.insert(request.id)
                unacknowledged.insert(request.id)
            }
            for id in unacknowledged {
                guard mayContinue(generation) else { return }
                do {
                    try await database.delete(SliccySharedTabCodec.requestRecordID(id))
                    if generation == accountGeneration { unacknowledged.remove(id) }
                } catch {
                    failure = Self.describe(error)
                }
            }
        }

        /// Opens a tab sent here behind the tab shown in the window the person
        /// last brought to the front, or among the app's own Spaces once that
        /// window closed: in the Space the sender named, or the one shown, or
        /// the first, whichever is unlocked first. Answers whether a tab opened.
        private func open(_ request: SliccySharedTabRequest) -> Bool {
            let front = activeWindow.flatMap { $0.isClosed ? nil : $0 }
            guard let window = front ?? browser, let url = URL(string: request.payload.url) else { return false }
            func unlocked(_ space: SpaceModel?) -> SpaceModel? {
                guard let space, isShared(space), !window.isDeleting(space.id) else { return nil }
                return space
            }
            let named = request.payload.group.flatMap(UUID.init(uuidString:)).flatMap(window.spaceModel)
            let spaces = window.workspaceModel?.spaces.models ?? []
            guard
                let space = unlocked(named) ?? unlocked(window.shownSpace)
                    ?? spaces.lazy.compactMap(unlocked).first
            else { return false }
            return window.openBackgroundTab(url: url, in: space.id) != nil
        }

        private static func describe(_ error: Error) -> String {
            switch (error as? CKError)?.code {
            case .notAuthenticated:
                #if os(macOS)
                    String(localized: "Sign in to iCloud in System Settings to share tabs.")
                #else
                    String(localized: "Sign in to iCloud in Settings to see the tabs on your Mac.")
                #endif
            case .networkFailure, .networkUnavailable:
                String(localized: "iCloud isn’t reachable. Tabs will sync when this device is online.")
            case .quotaExceeded:
                String(localized: "iCloud storage is full, so tabs can’t sync.")
            default:
                String(localized: "iCloud couldn’t sync tabs.")
            }
        }
    }
#endif
