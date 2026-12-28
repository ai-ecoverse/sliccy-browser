import Foundation

extension OfferedWindowAdopted: FollowedChange {
    /// An adopted window's page arrives through the `PageOpened` before it;
    /// the window that hosts it follows this change.
    @MainActor func apply(to state: CoreState) {}
}
