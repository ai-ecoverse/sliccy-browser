#if SLICCY_INTUNE
    import Foundation
    import IntuneMAMSwift
    import Observation
    import UIKit

    /// Microsoft Intune in Sliccy Browser. The account a person signs in with
    /// gets a Work Space only while the Intune App SDK enrolls it and its
    /// organization targets it with app protection policy. The core keeps the
    /// Space in a folder of its own, which the SDK protects for the account, and
    /// every window that shows it runs under the account's policy; every other
    /// Space, and private browsing, runs unmanaged.
    ///
    /// Only what the SDK says outright takes the Work Space away: a wipe, the
    /// account's removal, or word that the organization doesn't manage it. An
    /// account the SDK can't vouch for now, as before the device is unlocked,
    /// leaves the Space unopened and untouched.
    @MainActor
    @Observable
    final class SliccyIntune {
        // MARK: - Types

        /// What the SDK reported of a request, as the main actor reads it.
        struct Report: Sendable {
            let accountID: String
            let identity: String
            let code: IntuneMAMEnrollmentStatusCode
            let succeeded: Bool
            let reason: String?

            init(_ status: IntuneMAMEnrollmentStatus) {
                accountID = status.accountId
                identity = status.identity
                code = status.statusCode
                succeeded = status.didSucceed
                reason = status.errorString
            }
        }

        private struct WeakStore {
            weak var value: BrowserStore?
        }

        // MARK: - Static Variables

        static let shared = SliccyIntune()
        /// Whose the Work Space on this device is, by the account's Entra
        /// object ID, so another account never opens it.
        private static let ownerKey = ProductContainer.setting("sliccy.intune.workSpaceAccount")

        // MARK: - Variables

        /// The account the SDK enrolled, while its organization manages it.
        private(set) var managedAccountID: String?
        /// The name the account signed in with, to show in Settings.
        private(set) var accountName: String?
        /// Why the last sign-in left the device without a Work Space.
        private(set) var problem: String?
        private(set) var isSigningIn = false
        /// Why the Work Space the device keeps can't be opened now, or nil.
        /// Asking again after an unlock or a sign-in tries again.
        private(set) var unreadable: String?

        @ObservationIgnored private var browser: BrowserStore?
        @ObservationIgnored private var dataDeleter: (any BrowserSpaceDataDeleting)?
        @ObservationIgnored private let delegate = SliccyIntuneDelegate()
        /// The windows' stores whose next link from another app the SDK
        /// switched to the managed account, so the link opens in the Work Space.
        @ObservationIgnored private var managedLinkStores: Set<ObjectIdentifier> = []
        /// The store each window shows.
        @ObservationIgnored private var windowStores: [ObjectIdentifier: WeakStore] = [:]

        /// The Work Space of the persistent workspace, if it has one, also
        /// while it is being erased.
        var workSpace: SpaceModel? { browser?.spaceModels.first(where: \.isManaged) }

        private var owner: String? {
            get { UserDefaults.standard.string(forKey: Self.ownerKey) }
            set { UserDefaults.standard.set(newValue, forKey: Self.ownerKey) }
        }

        // MARK: - Initializers

        private init() {}

        // MARK: - Actions - Launch

        /// Brings the Work Space back into `browser`, the persistent workspace
        /// just opened, before any window shows it, when the SDK vouches for its
        /// account. One whose wipe was interrupted comes back only to be
        /// erased, whatever the account.
        func open(in browser: BrowserStore) {
            guard self.browser == nil else { return }
            self.browser = browser
            IntuneMAMEnrollmentManager.instance().delegate = delegate
            IntuneMAMPolicyManager.instance().delegate = delegate
            managedAccountID = Self.enrolledManagedAccount
            openWorkSpace()
        }

        /// Goes on once the app can erase Spaces' data with `dataDeleter`:
        /// finishes a wipe that was interrupted, gives the managed account its
        /// Work Space, and tries again whenever the device was unlocked or the
        /// app comes back.
        func attach(dataDeleter: any BrowserSpaceDataDeleting) {
            guard self.dataDeleter == nil else { return }
            self.dataDeleter = dataDeleter
            for name in [
                UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.didBecomeActiveNotification,
            ] {
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                    Task { @MainActor in await SliccyIntune.shared.refresh() }
                }
            }
            Task { await refresh() }
        }

        private static var enrolledManagedAccount: String? {
            guard let accountID = IntuneMAMEnrollmentManager.instance().enrolledAccountId(),
                IntuneMAMPolicyManager.instance().isAccountIdManaged(accountID)
            else { return nil }
            return accountID
        }

        /// Reads which account the SDK enrolled and whether its organization
        /// manages it, and gives that account its Work Space.
        func refresh() async {
            managedAccountID = Self.enrolledManagedAccount
            openWorkSpace()
            if workSpace?.isDeleting == true { await eraseWorkSpace() }
            guard let managedAccountID else { return }
            if let owner, owner != managedAccountID, !(await eraseWorkSpace()) { return }
            ensureWorkSpace()
        }

        // MARK: - Actions - Account

        /// Has the SDK sign the person in with their work account over
        /// `window` and enroll it.
        func signIn(over window: UIWindow?) {
            problem = nil
            isSigningIn = true
            IntuneMAMEnrollmentManager.instance().loginAndEnrollAccount(nil, on: window)
        }

        /// Removes the work account, which wipes the Work Space.
        func signOut() {
            guard let accountID = IntuneMAMEnrollmentManager.instance().enrolledAccountId() else {
                Task { await eraseWorkSpace() }
                return
            }
            IntuneMAMEnrollmentManager.instance().deRegisterAndUnenrollAccountId(accountID, withWipe: true)
        }

        /// What the SDK reported of an enrollment or policy request.
        func enrollmentEnded(_ report: Report) {
            isSigningIn = false
            accountName = report.identity.isEmpty ? accountName : report.identity
            switch report.code {
            case .accountNotLicensed, .licensedNotTargeted, .noPolicyReceived, .tenantMigration:
                problem = String(localized: "Your organization doesn’t manage Sliccy Browser for this account.")
                IntuneMAMEnrollmentManager.instance().deRegisterAndUnenrollAccountId(report.accountID, withWipe: true)
            case .loginCanceled:
                break
            default:
                if !report.succeeded, let reason = report.reason { problem = reason }
            }
            Task { await refresh() }
        }

        /// The SDK un-enrolled the account, or says why it could not.
        func unenrollmentEnded(_ report: Report) {
            isSigningIn = false
            guard report.succeeded || IntuneMAMEnrollmentManager.instance().enrolledAccountId() == nil else { return }
            Task { await eraseWorkSpace() }
        }

        // MARK: - Actions - Work Space

        /// Opens the Work Space the device keeps for the managed account,
        /// unless it is open. One that can't be read now changes nothing but
        /// `unreadable`, which windows and Settings tell.
        private func openWorkSpace() {
            guard let browser, workSpace == nil else { return }
            let isTheirs = managedAccountID != nil && (owner == nil || owner == managedAccountID)
            do throws(Rejection) {
                try browser.family.commit(
                    OpenManagedSpace(workspaceID: browser.family.workspaceID, accountIsManaged: isTheirs), from: browser
                )
                unreadable = nil
            } catch {
                unreadable = isTheirs ? error.managedSpaceUnreadable.map { String(localized: $0.message) } : nil
            }
            keepFolder()
        }

        /// Adds the Work Space when the device keeps none, and protects what it
        /// keeps on disk for the managed account.
        private func ensureWorkSpace() {
            guard let browser, let managedAccountID, unreadable == nil else { return }
            if workSpace == nil {
                try? browser.family.commit(
                    CreateManagedSpace(workspaceID: browser.family.workspaceID, spaceID: UUID()), from: browser)
                keepFolder()
            }
            guard workSpace?.isDeleting == false else { return }
            owner = managedAccountID
            protect(for: managedAccountID)
        }

        /// Deletes the Work Space with everything it kept, whether or not it
        /// could be opened, as an organization's wipe or a removed account asks.
        /// Answers whether nothing of it is left; the next launch or refresh
        /// goes on with the rest.
        @discardableResult
        func eraseWorkSpace() async -> Bool {
            guard let browser, let dataDeleter else { return false }
            managedAccountID = Self.enrolledManagedAccount
            for store in windowStores.values.compactMap(\.value) where store.shownSpace?.isManaged == true {
                showUnmanagedSpace(in: store)
            }
            if let space = workSpace, !space.isDeleting {
                try? await browser.deleteSpace(space.id, dataDeleter: dataDeleter)
            } else {
                _ = try? browser.family.commit(
                    EraseManagedSpace(workspaceID: browser.family.workspaceID), from: browser)
                keepFolder()
                await browser.family.spaceCleanupTask?.value
                await browser.resumePendingSpaceDeletions(dataDeleter: dataDeleter)
            }
            guard workSpace == nil else { return false }
            owner = nil
            accountName = managedAccountID == nil ? nil : accountName
            unreadable = nil
            return true
        }

        /// Tells what else keeps files for the Work Space where they go.
        private func keepFolder() {
            guard let space = workSpace, let storage = browser?.core.storageDirectory else { return }
            ManagedSpaceFolder.shared.keep(space, in: storage)
        }

        /// Has the SDK protect the Work Space's folder and the website data of
        /// its profile for `accountID`, and keeps both out of backups. The SDK
        /// does that only when the account's policy says so, and never undoes it.
        private func protect(for accountID: String) {
            guard let space = workSpace else { return }
            let store = BrowserLaunchEnvironment.current.websiteDataStoreIdentifier(forProfileID: space.ownProfileID)
            for var directory in [ManagedSpaceFolder.shared.url, Self.websiteData(ofStore: store)].compactMap(\.self) {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try? directory.setResourceValues(values)
                IntuneMAMFileProtectionManager.instance().protect(directory.path, accountId: accountID)
            }
        }

        /// Where WebKit keeps the website data of `store`: in its folder in the
        /// app's own, with the app's identifier in between on the Simulator, and
        /// spelled in lower case, which a device's file system tells apart.
        private static func websiteData(ofStore store: UUID) -> URL {
            let webKit = URL.libraryDirectory.appending(path: "WebKit", directoryHint: .isDirectory)
            let named = webKit.appending(path: Bundle.main.bundleIdentifier ?? "", directoryHint: .isDirectory)
            let root = FileManager.default.fileExists(atPath: named.path) ? named : webKit
            return root.appending(
                path: "WebsiteDataStore/\(store.uuidString.lowercased())", directoryHint: .isDirectory)
        }

        // MARK: - Actions - Windows

        /// Runs `window`, which `store` shows, under the managed account while
        /// it shows the Work Space and unmanaged otherwise. A window whose
        /// person cancels the account's checks leaves the Work Space.
        func windowShows(_ store: BrowserStore, isPrivate: Bool, in window: UIWindow) {
            windowStores[ObjectIdentifier(window)] = WeakStore(value: store)
            let managed = !isPrivate && store.shownSpace?.isManaged == true
            let accountID = managed ? managedAccountID ?? "" : ""
            IntuneMAMPolicyManager.instance().setUIPolicyAccountId(accountID, for: window) { result in
                guard managed, result != .success else { return }
                Task { @MainActor in self.showUnmanagedSpace(in: store) }
            }
        }

        /// The SDK needs `window` to run as `accountID`: the managed account
        /// shows the Work Space, an empty one another Space. A link from a
        /// managed app that asked for it opens in the Work Space.
        func switchWindow(_ window: UIWindow, to accountID: String, forLink: Bool) -> Bool {
            guard let store = windowStores[ObjectIdentifier(window)]?.value else { return false }
            if accountID.isEmpty {
                if store.shownSpace?.isManaged == true { showUnmanagedSpace(in: store) }
                return true
            }
            guard accountID == managedAccountID, let space = workSpace, !space.isDeleting else { return false }
            store.selectSpace(space.id)
            if forLink { managedLinkStores.insert(ObjectIdentifier(store)) }
            return true
        }

        /// The Space a link from another app opens in the window `store`
        /// shows, when the SDK said it came from a managed app: the Work Space.
        func takeLinkSpace(for store: BrowserStore) -> UUID? {
            guard managedLinkStores.remove(ObjectIdentifier(store)) != nil else { return nil }
            return workSpace?.id
        }

        private func showUnmanagedSpace(in store: BrowserStore) {
            guard let other = store.spaceModels.first(where: { !$0.isManaged }) else { return }
            store.selectSpace(other.id)
        }
    }
#endif
