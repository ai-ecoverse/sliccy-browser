import Foundation

extension CloseReady: RequestAnswer {
    /// A close preparation's end and its question about downloads in progress
    /// change no model: `CrestCore.prepareToClose` hears the end, and the
    /// question's presenter follows prompts.
    @MainActor func apply(to state: CoreState) {}
}

extension ClosePageAsked {
    /// A close that starts waiting on a page's question changes no model:
    /// the Apple apps present that question from the prompt itself. It sits
    /// beside the preparation's end, so the Xcode project needs no new file.
    @MainActor func apply(to state: CoreState) {}
}

extension TabPagesDismissed: FollowedChange {
    /// Tabs that closed change the session's own records, which come before
    /// this in the batch. The Mac windows of their workspace follow it, and
    /// let their pages go.
    @MainActor func apply(to state: CoreState) {}
}
