import Foundation

extension MediaSessionsChanged: FollowedChange {
    @MainActor func apply(to state: CoreState) {
        state.mediaSessions = self
    }
}
