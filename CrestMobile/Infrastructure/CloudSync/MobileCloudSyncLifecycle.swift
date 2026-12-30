import SwiftUI

/// Syncs iCloud around the app's trips to the background. iOS suspends the
/// app soon after it leaves the screen, and the transport's own schedule stops
/// with it: an edit made just before would wait on this device, and what other
/// devices sent meanwhile would wait for the next edit or for the person to
/// ask. So a window going to the background sends what is left to upload, and
/// the app syncs when it comes back, at most once a minute, so moving back and
/// forth between apps never queues sync after sync.
@MainActor
final class MobileCloudSyncLifecycle {
    // MARK: - Static Variables

    /// The least time between two syncs on return.
    static let returnInterval: Duration = .seconds(60)

    /// How long a window going to the background waits for this device's
    /// edits to reach iCloud, well inside the time iOS grants a background
    /// task.
    static let sendLimit: Duration = .seconds(10)

    // MARK: - Variables

    private let cloudSync: BrowserCloudSyncController
    private let core: CrestCore
    private let clock = ContinuousClock()
    /// Whether every window went to the background since the app was last
    /// active.
    private var wentToBackground = false
    private var lastReturnSync: ContinuousClock.Instant?

    // MARK: - Initializers

    init(cloudSync: BrowserCloudSyncController, core: CrestCore) {
        self.cloudSync = cloudSync
        self.core = core
    }

    // MARK: - Actions - Lifecycle

    /// Follows the app's phase, which is its most active window's: the app is
    /// in the background only once all its windows are, and back as soon as
    /// one of them is active again.
    func appPhaseDidChange(to phase: ScenePhase) {
        switch phase {
        case .background:
            wentToBackground = true
        case .active:
            guard wentToBackground else { return }
            wentToBackground = false
            syncOnReturn()
        default:
            break
        }
    }

    /// Syncs, sending the edits this device has yet to upload, before iOS
    /// suspends the app. A window going to the background calls it once its
    /// edits are saved and staged, inside the background task that keeps the
    /// app running, and it returns once the sync finishes or `sendLimit`
    /// passes. A sync already under way may have sent before those edits, so
    /// the core syncs again once it ends, and this waits for that one too. A
    /// sync the limit cuts short goes on while the app runs, and the next one
    /// finishes what it left. The core leaves iCloud's word for what it saved
    /// to a later save, which a suspended app may never reach, so this saves it
    /// before it returns.
    func sendPendingChanges() async {
        guard let pending = try? core.query(PendingUploads()), !pending.records.isEmpty else { return }
        let (finished, finish) = AsyncStream.makeStream(of: Void.self)
        let deadline = Task {
            do { try await Task.sleep(for: Self.sendLimit) } catch { return }
            finish.finish()
        }
        Task {
            await cloudSync.syncNow()
            finish.finish()
        }
        for await _ in finished {}
        deadline.cancel()
        await core.flushPendingSaves()
    }

    /// Fetches what other devices sent and sends this device's edits, unless a
    /// return synced less than `returnInterval` ago. The core decides the
    /// rest: nothing happens while sync is off or already running, and sync
    /// starts again if it had stopped.
    private func syncOnReturn() {
        let now = clock.now
        if let lastReturnSync, lastReturnSync.duration(to: now) < Self.returnInterval { return }
        lastReturnSync = now
        Task { await cloudSync.syncNow() }
    }
}
