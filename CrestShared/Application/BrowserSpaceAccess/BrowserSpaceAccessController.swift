import Foundation
import Observation

/// The app's one Space access controller. The core keeps the grants and the
/// request waiting on the device owner; this controller presents the system's
/// authentication prompt and answers the core with its result. Whether a Space
/// is locked is what the core published on the Space itself.
@Observable
@MainActor
final class BrowserSpaceAccessController {
    // MARK: - Types

    private struct WeakStore {
        weak var value: BrowserStore?
    }

    // MARK: - Variables

    private(set) var failure: BrowserSpaceAccessFailure?

    /// Tells the person, at the top of the window they are looking at, about a
    /// change to a Space's access that could not happen. The platform supplies
    /// it where it has such a place.
    @ObservationIgnored var announce: (@MainActor (String) -> Void)?

    @ObservationIgnored private let authenticator: any BrowserDeviceAuthenticating
    /// The core whose grants these are, once a store is attached.
    @ObservationIgnored private var core: CrestCore?
    /// The stores whose workspaces show the Spaces this controller unlocks.
    @ObservationIgnored private var stores: [WeakStore] = []

    /// The Space profile whose unlock is waiting on the device owner.
    var authenticatingAssignment: BrowserSpaceRuntimeAssignment? {
        core?.state.spaceAccess.first { $0.value.isAuthenticating }?.key
    }

    // MARK: - Initializers

    init(
        authenticator: any BrowserDeviceAuthenticating = SystemBrowserDeviceAuthenticator()
    ) {
        self.authenticator = authenticator
    }

    // MARK: - Actions - Stores

    /// Unlocks Spaces the workspace of `store` shows, through its core.
    func attach(_ store: BrowserStore) {
        core = store.core
        stores.removeAll { $0.value == nil || $0.value === store }
        stores.append(WeakStore(value: store))
    }

    // MARK: - Actions - Access

    /// Whether this process may not show the Space, as the core published it.
    func isLocked(_ space: SpaceModel) -> Bool { space.isLocked }

    func isAuthenticating(_ space: BrowserSpaceIdentity) -> Bool {
        isAuthenticating(space.id)
    }

    /// Whether an unlock of the Space waits on the device owner. The core
    /// names each Space under its own profile, which never changes, whatever
    /// profile it browses with as a member of a group.
    private func isAuthenticating(_ spaceID: UUID) -> Bool {
        core?.state.spaceAccess.contains { $0.key.spaceID == spaceID && $0.value.isAuthenticating } == true
    }

    /// Authentication authorizes one profile identity. A window may replace or
    /// delete that profile while the system prompt is awaiting a response. A
    /// change the core refuses is announced, and the Space keeps the access
    /// the core holds.
    @discardableResult
    func updatePolicy(
        _ policy: SpaceAccessPolicy,
        matching assignment: BrowserSpaceRuntimeAssignment,
        in browser: BrowserStore
    ) async -> Bool {
        guard let space = browser.spaceModel(matching: assignment) else { return false }
        if policy == .open {
            guard await unlock(space) else { return false }
        }
        guard browser.spaceModel(matching: assignment) != nil else { return false }
        guard browser.updateSpaceAccessPolicy(policy, in: assignment.spaceID) == nil else {
            announce?(String(localized: "Couldn’t change the lock on “\(space.settings.name)”"))
            return false
        }
        return true
    }

    /// Asks the device owner to unlock a Space of the read model, answering
    /// whether it is unlocked afterwards. One request waits at a time; only
    /// its own answer can unlock the Space, so a lock while the prompt is up
    /// keeps it locked.
    @discardableResult
    func unlock(_ space: SpaceModel) async -> Bool {
        guard space.isLocked else { return true }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        guard let core, let workspace = store(showing: assignment)?.family.workspaceID else {
            failure = .authenticationUnavailable
            return false
        }
        let name = space.settings.name
        let request = UUID()
        do throws(Rejection) {
            try core.send(BeginUnlockingSpace(workspaceID: workspace, spaceID: space.id, requestID: request))
        } catch {
            if error.authenticationBusy != nil { return false }
            failure = .authenticationUnavailable
            return false
        }
        guard isAuthenticating(space.id) else { return !space.isLocked }
        failure = nil
        do {
            let authenticated = try await authenticator.authenticate(
                reason: String(
                    localized: "Authenticate to unlock the \(name) Space in Crest."
                )
            )
            guard finish(request, for: space.id, authenticated: authenticated) else {
                if authenticated { announce?(String(localized: "“\(name)” locked again. Try again.")) }
                return false
            }
            guard authenticated else {
                failure = .authenticationDenied
                return false
            }
            return true
        } catch {
            guard finish(request, for: space.id, authenticated: false) else { return false }
            failure = .authenticationUnavailable
            return false
        }
    }

    /// Asks the device owner to unlock a Space its identity views draw, which
    /// a store must still show.
    @discardableResult
    func unlock(_ space: BrowserSpaceIdentity) async -> Bool {
        guard let shown = store(showing: space.assignment)?.spaceModel(matching: space.assignment) else {
            failure = .authenticationUnavailable
            return false
        }
        return await unlock(shown)
    }

    func lock(_ spaceID: UUID) {
        _ = try? core?.send(LockSpace(spaceID: spaceID))
    }

    /// The scene went inactive, which the system's own authentication prompt
    /// also causes: while an unlock waits on it, nothing locks.
    func lockAllForInactiveScene() {
        _ = try? core?.send(LockAllSpaces(sceneWentInactive: true))
    }

    func lockAll() {
        _ = try? core?.send(LockAllSpaces(sceneWentInactive: false))
    }

    /// Answers the core's waiting request, and whether it was still the one
    /// waiting.
    private func finish(_ request: UUID, for spaceID: UUID, authenticated: Bool) -> Bool {
        (try? core?.send(
            FinishUnlockingSpace(spaceID: spaceID, requestID: request, authenticated: authenticated))) != nil
    }

    /// The attached store that shows the Space profile.
    private func store(showing assignment: BrowserSpaceRuntimeAssignment) -> BrowserStore? {
        stores.compactMap(\.value).first { $0.spaceModel(matching: assignment) != nil }
    }
}
