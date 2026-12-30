import Foundation

extension TransientPageIconFound: FollowedChange {
    /// The engine's binding keeps the image; whatever shows the page follows
    /// this change and reads it there.
    @MainActor func apply(to state: CoreState) {}
}
