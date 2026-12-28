import Foundation

extension NoticeDue {
    /// Says the notice in the window the person is looking at; the read model
    /// keeps nothing.
    @MainActor func apply(to state: CoreState) {
        BrowserNoticeCenter.shared.post(.worded(by: notice))
    }
}
