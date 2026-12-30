import Foundation

extension TabsOpened: FollowedChange {
    /// Opening changes no state of its own: the tabs arrive in the
    /// `TabsChanged` before it, and the window that opened them follows
    /// this change.
    @MainActor func apply(to state: CoreState) {}
}
