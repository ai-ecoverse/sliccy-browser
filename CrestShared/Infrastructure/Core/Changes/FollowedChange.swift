import Foundation

/// Something the core did that callers hear of by its type, through
/// `CrestCore.follow`.
protocol FollowedEvent {}

/// A change callers follow by its type. They hear each one once `state` has
/// applied its whole batch, in the order `CrestCore.apply` gives the kinds.
protocol FollowedChange: CoreChange, FollowedEvent {}

extension FollowedChange {
    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        apply(to: core.state)
        batch.note(self, as: Self.self)
    }
}
