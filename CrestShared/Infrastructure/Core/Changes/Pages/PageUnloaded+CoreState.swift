import Foundation

extension PageUnloaded: FollowedChange {
    /// An unloaded page is removed by the `PageRemoved` before it; its owner
    /// follows this change. The core already closed what the page's engine held,
    /// so the owner lets the page go without releasing it.
    @MainActor func apply(to state: CoreState) {}
}
