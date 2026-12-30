import XCTest

@testable import CrestMobile

extension BrowserStore {
    /// Shows the first tab of the shown Space, as a person who picks it does.
    /// A new window on an iPhone or iPad opens on the Start Page.
    func showFirstTab() throws {
        selectTab(try XCTUnwrap(shownSpace?.tabs.models.first?.id))
    }
}
