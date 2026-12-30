import SwiftUI

/// The selection of the tab a window shows, where a layout stands its tabs
/// outside the sidebar's list: on pinned tiles in a line and on the open
/// tabs' chips. It is one surface in the sidebar's look, which glides from
/// the tile or chip the window showed to the one it shows now, wherever each
/// stands, over the window between them.
///
/// At rest the tile or chip of the shown tab draws its own selection. On the
/// way, `glide` moves one surface: each piece that holds tiles or chips draws
/// it under their icons and titles, and the window lays it over everything
/// else it passes. What it leaves and what it heads for hold their own
/// selection back until it lands.
@MainActor
@Observable
final class BrowserLayoutSelection {
    // MARK: - Types

    /// Where a tab's tile or chip lies in the window, and what the selection
    /// wears there.
    struct Place: Equatable {
        /// In the window's global space.
        var frame: CGRect
        var cornerRadius: CGFloat
        var accent: Color
        var isPinned: Bool

        var pose: BrowserSidebarSelectionGlide.Pose {
            .init(frame: frame, cornerRadius: cornerRadius, accent: accent, isPinned: isPinned)
        }
    }

    /// What the window shows: the Space, and its tab there.
    struct Shown: Equatable {
        var spaceID: UUID?
        var tabID: UUID?
    }

    /// One view's part in the selection, which it owns, so a view that goes
    /// never takes away what another of the same tab has put in its place.
    @MainActor
    final class Holder {}

    // MARK: - Variables

    /// Moves the surface, and says what each tab draws on its way.
    let glide = BrowserSidebarSelectionGlide()
    /// Where each tab's tile or chip lies, and whose view said so.
    @ObservationIgnored private var places: [UUID: (holder: ObjectIdentifier, place: Place)] = [:]
    /// Where each piece that draws the moving surface under its own icons
    /// and titles stands in the window: the window lays it over everything
    /// else.
    @ObservationIgnored private(set) var rooms: [ObjectIdentifier: CGRect] = [:]

    // MARK: - Actions - Reading

    /// What a tile or chip of `tabIDs` draws while the selection is on its
    /// way from one of them or to one, or nil where it draws its own.
    /// Reading it observes those tabs alone.
    func look(of tabIDs: [UUID]) -> BrowserSidebarRowLook? {
        for tabID in tabIDs {
            if let look = glide.look(of: tabID) { return look }
        }
        return nil
    }

    // MARK: - Actions - Following

    /// Takes the selection from what the window showed to what it shows now,
    /// with `animation`: along its spring where both lie in a piece and in
    /// the same Space, and otherwise at once.
    func follow(from previous: Shown, to current: Shown, animation: Animation?) {
        glide.forgetHolds(beyond: places.count) { [places] in places[$0] != nil }
        guard let animation, previous.spaceID == current.spaceID, let sourceID = previous.tabID,
            let destinationID = current.tabID, let source = places[sourceID]?.place,
            let destination = places[destinationID]?.place, source.frame != destination.frame
        else { return glide.land() }
        glide.move(
            from: .init(tabID: sourceID, pose: source.pose), to: .init(tabID: destinationID, pose: destination.pose),
            destinationDrawsItself: false, animation: animation)
    }

    // MARK: - Mutators

    /// Says the tile or chip of `holder` lies at `place` for each of
    /// `tabIDs`.
    func set(_ place: Place, of tabIDs: [UUID], by holder: Holder) {
        let id = ObjectIdentifier(holder)
        for tabID in tabIDs {
            places[tabID] = (id, place)
        }
    }

    /// Forgets where the tile or chip of `holder` lay for `tabIDs`, but where
    /// another view has said since.
    func remove(_ tabIDs: [UUID], by holder: Holder) {
        let id = ObjectIdentifier(holder)
        for tabID in tabIDs where places[tabID]?.holder == id {
            places[tabID] = nil
        }
    }

    /// Says the piece of `holder` stands at `room` in the window, or no
    /// longer stands.
    func set(room: CGRect?, by holder: Holder) {
        rooms[ObjectIdentifier(holder)] = room
    }
}

extension EnvironmentValues {
    /// The selection a window's layout moves between the tiles and chips of
    /// the Space it shows, or nil where they draw their own, as in another
    /// Space's page or the layout editor's picture.
    @Entry var browserLayoutSelection: BrowserLayoutSelection? = nil
}
