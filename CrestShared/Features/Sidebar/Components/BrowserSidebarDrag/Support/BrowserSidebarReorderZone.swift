import CoreGraphics
import Foundation

/// A measured region that can accept a lifted sidebar item: a list, a
/// collapsed folder's row, the place that saves, a Space's segment or the
/// page's cards. The core
/// ranks the zones a lift reaches and aims it at one.
struct BrowserSidebarReorderZone: Equatable, Sendable {
    // MARK: - Types

    /// What a lift over the zone aims at, as the core takes it, and the run
    /// of rows it is when it is one.
    struct Target: Equatable, Sendable {
        // MARK: - Variables

        /// The place as the core aims a lift at it.
        let carry: CarryZoneTarget
        /// The run the zone is, or nil for a folder, a Space or the page.
        let section: BrowserSidebarReorderSection?

        // MARK: - Actions - Factories

        /// An ordered run of rows.
        static func section(_ section: BrowserSidebarReorderSection) -> Self {
            Self(carry: .carrySectionZone(CarrySectionZone(list: section.carrySection)), section: section)
        }

        /// A collapsed folder's row: dropping in its middle lands the item
        /// inside the folder.
        static func folder(_ folderID: UUID) -> Self {
            Self(carry: .carryFolderZone(CarryFolderZone(folderID: folderID)), section: nil)
        }

        /// A Space picker segment: dropping moves the item to that Space.
        static func space(_ assignment: BrowserSpaceRuntimeAssignment) -> Self {
            Self(carry: .carrySpaceZone(CarrySpaceZone(spaceID: assignment.spaceID)), section: nil)
        }

        /// A place that stands for the Space's saved tabs where the list does
        /// not show them: dropping there saves the item, after the last of them.
        static var saved: Self {
            Self(carry: .carrySavedZone(CarrySavedZone()), section: nil)
        }

        /// The window's web-content area for a Space: dropping a tab there adds
        /// it to the cards already on show.
        static func splitContent(_ assignment: BrowserSpaceRuntimeAssignment) -> Self {
            Self(carry: .carryPageZone(CarryPageZone(spaceID: assignment.spaceID)), section: nil)
        }
    }

    // MARK: - Variables

    let target: Target
    var frame: CGRect
    var minimumHeight: CGFloat = 0
    var supportsTouch = false
    /// How the pinned tabs stand where the zone takes them.
    var pinnedArrangement = BrowserPinnedTabArrangement.grid
    /// Whether the zone opens as a lift begins and takes its room then, as a
    /// Space's pinned section does while the Space has no pins; any other
    /// holds still while a lift moves the rows around it.
    var opensForLift = false
    /// The Space whose page drew the zone, or nil for one outside every
    /// Space's page, such as the Space switcher's or the page area's. A lift
    /// aimed at one Space's column reaches only its zones and those of none.
    var space: BrowserSpaceRuntimeAssignment? = nil
    /// The strip of the layout that drew the zone, or nil for a sidebar's.
    var holder: UUID? = nil
    /// How the zone's holder lays its rows out, or nil for as its section
    /// stands in a sidebar.
    var arrangement: CarryArrangement? = nil
    /// How long a row carried in from elsewhere stands along the zone's
    /// line, or nil for as tall as a sidebar's row.
    var arrivingLength: CGFloat? = nil
    /// The measures of the cards the zone's list lays out, or nil for a list
    /// of rows and for the pinned tabs, which bring their own.
    var tiles: CarryTiles? = nil

    /// Whether the zone lays its rows out as tiles: the pinned tabs.
    private var laysOutTiles: Bool { arrangement == nil && target.section?.usesGridOrdering == true }

    // MARK: - Actions - Carrying

    /// The zone as the core reads it, clipped by the scroll region
    /// `scrollRegionID` and the sidebar viewport `viewportID` name. Pinned
    /// tabs carry the measures their tiles stand in.
    @MainActor
    func carryZone(scrollRegionID: UUID?, viewportID: UUID?) -> CarryZone {
        CarryZone(
            target: target.carry, frame: LayoutFrame(frame), minimumHeight: minimumHeight, spaceID: space?.spaceID,
            scrollRegionID: scrollRegionID, viewportID: viewportID, holder: holder,
            arrangement: arrangement
                ?? (laysOutTiles ? pinnedArrangement.carryArrangement : target.section?.arrangement ?? .listDown),
            tiles: tiles
                ?? (laysOutTiles ? pinnedArrangement.carryTiles(width: frame.width, touch: supportsTouch) : nil),
            arrivingLength: arrivingLength.map(Double.init))
    }
}
