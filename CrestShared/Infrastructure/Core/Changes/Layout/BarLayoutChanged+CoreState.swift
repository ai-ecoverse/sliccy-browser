import Foundation

extension BarLayoutChanged {
    @MainActor func apply(to state: CoreState) {
        state.barLayout = layout
        state.barLayoutHistory = history
    }

    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        apply(to: core.state)
    }
}
