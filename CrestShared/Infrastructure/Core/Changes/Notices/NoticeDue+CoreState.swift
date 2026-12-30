import Foundation

extension NoticeDue {
    /// Says the notice in the window the person is looking at, or in the next
    /// one that shows; the read model keeps nothing.
    @MainActor func apply(to state: CoreState) {
        BrowserNoticeCenter.shared.postOnceShown(.worded(by: notice))
    }
}
