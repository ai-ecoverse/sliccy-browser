import Foundation

extension WindowBroughtForward: FollowedChange {
    /// What the window shows arrives through the `WindowChanged` before it;
    /// the window itself follows this change and comes forward.
    @MainActor func apply(to state: CoreState) {}
}
