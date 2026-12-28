import Foundation

extension OfferedPageAdopted: FollowedChange {
    /// An adopted page arrives through the `PageOpened` before it; the window
    /// that hosts it follows this change.
    @MainActor func apply(to state: CoreState) {}
}
