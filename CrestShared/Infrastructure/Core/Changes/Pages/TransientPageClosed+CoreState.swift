import Foundation

extension TransientPageClosed: FollowedChange {
    /// The page stays in `state` until whatever shows it lets it go; its
    /// owner follows this change.
    @MainActor func apply(to state: CoreState) {}
}
