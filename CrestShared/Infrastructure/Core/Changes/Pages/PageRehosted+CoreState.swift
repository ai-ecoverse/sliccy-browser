import Foundation

extension PageRehosted {
    /// The `PageChanged` before it carries the page on its new engine, so the
    /// read model keeps nothing.
    @MainActor func apply(to state: CoreState) {}
}

extension ProtectedMediaOffered: FollowedChange {
    /// The page stays where it is; those who make the offer to the person
    /// follow this change. It sits beside the move it may lead to, so the
    /// Xcode project needs no new file.
    @MainActor func apply(to state: CoreState) {}
}

extension ProtectedMediaUnplayable {
    /// The Apple apps always have an engine that plays protected media, so a
    /// page offers it (`ProtectedMediaOffered`) and this never arrives; the
    /// read model keeps nothing.
    @MainActor func apply(to state: CoreState) {}
}
