import Foundation

/// What the core asks of the platform. Whoever does the work follows it: a
/// window's sidebar brings a row into view, a window shows its sidebar for a
/// moment, and the app says a download finished.
extension PlatformActionRequested: FollowedChange {
    /// Shows the retry notice from a deferred link route.
    @MainActor func apply(to state: CoreState) {
        guard case .showRejectionNotice(let notice) = action,
            case .linkRouteUnavailable = notice.rejection,
            let message = notice.rejection.message
        else { return }
        BrowserNoticeCenter.shared.post(.failure(String(localized: message)))
    }
}
