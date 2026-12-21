import Foundation

struct BrowserRootSelectionSnapshot: Equatable {
    let tabID: UUID?
    let spaceID: UUID
    /// The tabs the window shows side by side.
    let cardIDs: [UUID]
}
