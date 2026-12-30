import Foundation

@MainActor
protocol BrowserStoreInteractionObserving: AnyObject {
    func browserWillResetSession()
    /// A tab opened behind the page the person is using, which the window confirms.
    func browserDidOpenBackgroundTab()
    /// A tab the window opened in the Space it shows. Every window's own sidebar brings the tab's row into
    /// view, on the Mac and on iPhone and iPad alike.
    func browserDidOpenTab(_ tabID: UUID, in spaceID: UUID)
}
