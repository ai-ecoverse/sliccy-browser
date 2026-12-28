import Foundation

extension DeviceAppearance: FollowedEvent {}

extension DeviceAppearanceChanged {
    @MainActor func apply(to state: CoreState) {
        state.deviceAppearance = appearance
    }

    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        apply(to: core.state)
        batch.deviceAppearance = appearance
    }
}
