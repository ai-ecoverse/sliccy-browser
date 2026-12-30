import Foundation

extension ElementsUnblocked: RequestAnswer {
    /// Blocked elements that show again change no model:
    /// `CrestCore.unblockElements` hears it.
    @MainActor func apply(to state: CoreState) {}
}
