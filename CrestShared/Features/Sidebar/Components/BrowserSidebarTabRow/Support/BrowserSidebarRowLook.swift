import SwiftUI

/// How much of the selection a tab row draws itself.
///
/// A row draws all of it wherever nothing else does. The Mac's sidebar list
/// moves the selection between its rows on a surface of its own, and says
/// here what each row draws meanwhile, so the selection is only ever in one
/// place.
struct BrowserSidebarRowLook: Equatable, Sendable {
    // MARK: - Static Variables

    /// A tab that is not selected, or that the selection is still on its way
    /// to.
    static let resting = BrowserSidebarRowLook()
    /// The selected tab, on a surface the row draws.
    static let selected = BrowserSidebarRowLook(readsSelected: true, drawsSurface: true)
    /// The selected tab as it lies on a surface drawn under it.
    static let ink = BrowserSidebarRowLook(readsSelected: true)
    /// The selected tab while the selection carries it, as at the list's
    /// edge: the row keeps its place and shows nothing in it.
    static let carried = BrowserSidebarRowLook(isCarried: true)
    /// How much of a carried row shows: none to the eye, and still enough
    /// for SwiftUI to let the row take presses and keep it for VoiceOver.
    private static let carriedOpacity = 0.001

    // MARK: - Variables

    /// Whether the row's icon and title read as they do on the selection.
    var readsSelected = false
    /// Whether the row draws the selection's surface under them.
    var drawsSurface = false
    /// Whether the row shows elsewhere, carried by the selection.
    var isCarried = false

    var opacity: Double { isCarried ? Self.carriedOpacity : 1 }
}

extension EnvironmentValues {
    /// The look a row keeps, whatever its tab is, as a picture of one does.
    @Entry var browserSidebarRowLook: BrowserSidebarRowLook? = nil
}
