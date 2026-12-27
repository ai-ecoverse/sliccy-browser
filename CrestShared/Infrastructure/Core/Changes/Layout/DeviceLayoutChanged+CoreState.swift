import Foundation

extension DeviceLayoutChanged {
    @MainActor func apply(to state: CoreState) {
        state.deviceLayout = layout
        state.deviceLayoutHistory = history
    }

    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        apply(to: core.state)
    }
}
