import SwiftUI

/// Independent interaction features supplied by the shell. Touch and hover may coexist.
struct BrowserInteractionCapabilities: Equatable, Sendable {
    /// Enables affordances revealed by a resting pointer.
    var supportsHover = true

    /// Keeps touch-sized targets available, including when a pointer is attached.
    var supportsTouch = false

    /// Reserves drop targets at section boundaries for imprecise input, with a
    /// landing band at the end of each run.
    var reservesReorderSectionZones = false

    /// Uses the system navigation transition when a row pushes a page.
    var usesNativeNavigationTransition = false

    /// Registers a matched-geometry anchor only when a promoted surface has a matching destination.
    var pairsRowWithPromotedSurface = true

    /// Allows drag, drop, and organization menus. Appearance previews disable this.
    var supportsOrganization = true

    /// Allows selecting multiple sidebar items for shared batch actions.
    var supportsMultiSelection = true

    /// Moves the window when the sidebar's empty space is dragged. A
    /// sidebar drawn as a card that is itself picked up turns this off.
    var movesWindowFromEmptySpace = true

    /// Offers a new tab from the New Tab row, the Space's menu and a double
    /// click on the sidebar's empty space. A sidebar drawn as a card of the
    /// Space manager turns this off, since a new tab would leave it.
    var opensNewTabs = true

    var allowsMultiSelection: Bool { supportsOrganization && supportsMultiSelection }

    /// Whether the sidebar picks in a mode of its own, with a circle on every
    /// row, rather than with Command and Shift: a finger has neither key.
    var picksByTapping: Bool { allowsMultiSelection && supportsTouch }

    /// The least a control gives the least precise input the shell accepts.
    var minimumHitTarget: CGFloat { supportsTouch ? CrestLayout.touchHitTarget : CrestLayout.pointerHitTarget }
}

extension EnvironmentValues {
    @Entry var browserInteractionCapabilities = BrowserInteractionCapabilities()
}
