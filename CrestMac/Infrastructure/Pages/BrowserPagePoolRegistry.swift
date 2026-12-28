import Foundation

@MainActor
final class BrowserPagePoolRegistry: BrowserSpaceDataDeleting {

    private final class WeakPool {
        weak var value: BrowserPagePool?

        init(_ value: BrowserPagePool) {
            self.value = value
        }
    }

    private final class WeakWindowRuntime {
        weak var browser: BrowserStore?
        weak var pages: BrowserPagePool?

        init(browser: BrowserStore, pages: BrowserPagePool) {
            self.browser = browser
            self.pages = pages
        }
    }

    private let primary: BrowserPagePool
    private var pools: [ObjectIdentifier: WeakPool] = [:]
    private var windowRuntimes: [UUID: WeakWindowRuntime] = [:]
    private var spacesDeletingData: Set<UUID> = []

    init(primary: BrowserPagePool) {
        self.primary = primary
        primary.browser.core.follow(TabPagesDismissed.self, owner: self) { [weak self] in self?.letGo($0) }
    }

    /// Lets go of the pages of the tabs a workspace closed, and shows what
    /// each of its windows shows now. A pool no window presents, as the
    /// primary one, would load the page of a tab nobody sees.
    private func letGo(_ dismissed: TabPagesDismissed) {
        for runtime in windowRuntimes.values {
            guard let browser = runtime.browser, let pages = runtime.pages, !browser.isClosed,
                browser.window.workspaceID == dismissed.workspaceID
            else { continue }
            pages.reconcile()
            pages.select()
        }
    }

    func register(_ pool: BrowserPagePool) {
        pools[ObjectIdentifier(pool)] = WeakPool(pool)
    }

    /// Registers `pool` as the pages of window `windowID`, which `browser`
    /// is while it is open.
    func register(
        _ pool: BrowserPagePool,
        browser: BrowserStore,
        for windowID: UUID
    ) {
        guard browser.isOpen(as: windowID) else { return }
        register(pool)
        windowRuntimes[windowID] = WeakWindowRuntime(
            browser: browser,
            pages: pool
        )
    }

    func unregister(_ pool: BrowserPagePool) {
        pools.removeValue(forKey: ObjectIdentifier(pool))
    }

    /// Unregisters `pool` as the pages of window `windowID`, leaving the
    /// pages of a window since opened under that identity in place.
    func unregister(_ pool: BrowserPagePool, for windowID: UUID) {
        unregister(pool)
        guard windowRuntimes[windowID]?.pages === pool else { return }
        windowRuntimes.removeValue(forKey: windowID)
    }

    /// The primary pool and every other pool still registered.
    var livePools: [BrowserPagePool] {
        pools = pools.filter { $0.value.value != nil }
        return [primary] + pools.values.compactMap(\.value).filter { $0 !== primary }
    }

    func runtime(for windowID: UUID) -> BrowserPagePoolWindowRuntime? {
        guard let runtime = windowRuntimes[windowID],
            let browser = runtime.browser,
            let pages = runtime.pages
        else {
            windowRuntimes.removeValue(forKey: windowID)
            return nil
        }
        return BrowserPagePoolWindowRuntime(browser: browser, pages: pages)
    }

    /// Releases every window's pages in the Space, then its data. The Space's
    /// deletion is already recorded in the session, so the core opens no new
    /// page there while this runs.
    func deleteData(for deletion: SpaceDeletionState) async throws {
        guard spacesDeletingData.insert(deletion.spaceID).inserted else { return }
        defer { spacesDeletingData.remove(deletion.spaceID) }

        BrowserFolderGrants.shared.forgetAll(for: deletion)
        for pool in livePools where pool !== primary {
            await pool.releaseWindowRuntime(for: deletion)
        }
        try await primary.deleteData(for: deletion)
    }
}
