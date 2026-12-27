import Foundation

extension SiteZoomChanged: FollowedChange {
    /// The read model holds no site zoom: each page asks the core for its
    /// site's when it heads there, then follows these changes.
    @MainActor func apply(to state: CoreState) {}
}
