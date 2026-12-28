import SwiftUI

/// The tab group that stands open over the lists around, grown out of its
/// card. The card gives up its place, its rename field and the mark its shown
/// tab's page zooms from for as long as the group stands in for it.
struct BrowserOpenGroup: Equatable {
    let groupID: UUID
    /// Whether the group is open or opening, rather than on its way out.
    let isOpen: Bool
    /// Whether the group goes back into its card as it closes, which then
    /// takes VoiceOver's focus back.
    let returnsToCard: Bool
}

extension EnvironmentValues {
    /// The tab group that stands open over the lists around, or nil for none.
    @Entry var openGroup: BrowserOpenGroup?
}
