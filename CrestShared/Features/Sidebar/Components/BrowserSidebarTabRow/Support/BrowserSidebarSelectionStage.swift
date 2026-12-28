import SwiftUI

/// Where a list that moves the selection between its rows says what each row
/// draws of it, and hears where those rows lie. The pinned tiles above the
/// list take part in it while the list leads them.
///
/// Each tab's look is observed on its own, so the selection leaving one row
/// for another redraws those two and no list.
@MainActor
final class BrowserSidebarSelectionStage {
    // MARK: - Types

    @MainActor
    @Observable
    fileprivate final class Row: BrowserStoreFirstObservable {
        var look: BrowserSidebarRowLook {
            get { observed(\.lookStorage, as: \.look) }
            set { publish(newValue, into: \.lookStorage, as: \.look) }
        }
        @ObservationIgnored private(set) var lookStorage = BrowserSidebarRowLook.resting
        #if os(macOS)
            /// The accent last read by the pin, including a late favicon.
            @ObservationIgnored var tileAccent: Color?
            /// The corner radius the pin's tile wears where it wears one of
            /// its own, as a line of pins outside the sidebar does, or nil
            /// for the sidebar's.
            @ObservationIgnored var tileCornerRadius: CGFloat?
        #endif
    }

    /// Whether the list leads the pinned tiles.
    @MainActor
    @Observable
    fileprivate final class Tiles: BrowserStoreFirstObservable {
        /// The tiles another Space's shown tab has selected, or nil while
        /// the list leads no tile.
        var shownElsewhere: Set<UUID>? {
            get { observed(\.shownElsewhereStorage, as: \.shownElsewhere) }
            set { publish(newValue, into: \.shownElsewhereStorage, as: \.shownElsewhere) }
        }
        @ObservationIgnored private var shownElsewhereStorage: Set<UUID>?
    }

    // MARK: - Static Variables

    /// How many rows of tabs that are gone the stage keeps before it lets go
    /// of them.
    private static let staleRowAllowance = 64

    // MARK: - Variables

    private var rows: [UUID: Row] = [:]
    private let tiles = Tiles()
    /// Told as a tab's row draws a look, in the update that draws it.
    var rowDidDraw: ((UUID, BrowserSidebarRowLook) -> Void)?
    /// Told that a row inside a folder or a split, or a pinned tile, was laid
    /// out elsewhere, or went away.
    var rowDidMove: ((BrowserSidebarReorderItemID) -> Void)?
    #if os(macOS)
        /// A site can supply a new color as the selection lands on its pin.
        var tileAccentDidChange: ((UUID) -> Void)?
    #endif
    /// The editor belongs to the real row, even while the selection carries
    /// a picture of it at the edge.
    var willEditRow: ((UUID) -> Void)?
    /// Told that a tab's row no longer shows its rename field, in the update
    /// that takes the field away.
    var rowDidEndRenaming: ((UUID) -> Void)?
    /// The tab whose row shows its rename field, unobserved.
    private(set) var renamingTabID: UUID?
    /// The list that last took the stage, which alone lets the tiles go: a
    /// list that comes back for the Space can take it before the one it
    /// replaces lets go.
    private weak var holder: AnyObject?

    // MARK: - Actions - Reading

    /// What the row of `tabID` draws. Reading it observes that row alone.
    func look(of tabID: UUID) -> BrowserSidebarRowLook {
        let look = row(of: tabID).look
        rowDidDraw?(tabID, look)
        return look
    }

    /// What the row of `tabID` was last asked to draw, unobserved.
    func askedLook(of tabID: UUID) -> BrowserSidebarRowLook {
        rows[tabID]?.lookStorage ?? .resting
    }

    /// What the pinned tile of `tabID` draws, or nil while the list leads no
    /// tile and each draws its own selection. Reading it observes that tile,
    /// and whether the list leads them.
    func tileLook(of tabID: UUID) -> BrowserSidebarRowLook? {
        let look = look(of: tabID)
        guard let shownElsewhere = tiles.shownElsewhere else { return nil }
        return shownElsewhere.contains(tabID) ? .selected : look
    }

    /// Whether a list leads the pinned tiles, moving the selection to and
    /// from them itself. Reading it observes whether one does.
    var leadsTiles: Bool { tiles.shownElsewhere != nil }

    #if os(macOS)
        func tileAccent(of tabID: UUID) -> Color? {
            rows[tabID]?.tileAccent
        }

        /// The corner radius the tile of `tabID` wears, where it wears one
        /// of its own, so the selection lands on it in its shape.
        func tileCornerRadius(of tabID: UUID) -> CGFloat? {
            rows[tabID]?.tileCornerRadius
        }
    #endif

    private func row(of tabID: UUID) -> Row {
        if let row = rows[tabID] { return row }
        let row = Row()
        rows[tabID] = row
        return row
    }

    // MARK: - Mutators

    /// Has the row of `tabID` draw `look`. One that draws it already is left
    /// alone, however often a scroll asks.
    func show(_ look: BrowserSidebarRowLook, of tabID: UUID) {
        guard askedLook(of: tabID) != look else { return }
        row(of: tabID).look = look
    }

    /// Leads the pinned tiles from now on, but for those `shownElsewhere`,
    /// which stay selected, or lets each draw its own selection for nil.
    func leadTiles(shownElsewhere: Set<UUID>?) {
        tiles.shownElsewhere = shownElsewhere
    }

    /// Has `holder` move the selection on the stage from now on.
    func take(by holder: AnyObject) {
        self.holder = holder
    }

    /// Whether `holder` was the last to take the stage.
    func isHeld(by holder: AnyObject) -> Bool {
        self.holder === holder
    }

    #if os(macOS)
        func recordAccent(_ accent: Color, of tabID: UUID) {
            let row = row(of: tabID)
            guard row.tileAccent != accent else { return }
            row.tileAccent = accent
            tileAccentDidChange?(tabID)
        }

        /// The tile of `tabID` wears `cornerRadius`, or the sidebar's for nil.
        func recordCornerRadius(_ cornerRadius: CGFloat?, of tabID: UUID) {
            row(of: tabID).tileCornerRadius = cornerRadius
        }
    #endif

    /// The row of `tabID` shows its rename field.
    func beginRenaming(_ tabID: UUID) {
        renamingTabID = tabID
    }

    /// The row of `tabID` no longer shows its rename field. Another row may
    /// have begun a rename before this one's field went, and keeps it.
    func endRenaming(_ tabID: UUID) {
        if renamingTabID == tabID { renamingTabID = nil }
        rowDidEndRenaming?(tabID)
    }

    /// Forgets a rename under way, as the list stops giving its rows the
    /// stage and so would not hear it end.
    func forgetRenaming() {
        renamingTabID = nil
    }

    /// Lets go of the rows of tabs that are gone, once they outnumber the
    /// Space's `tabCount` by enough to be worth looking for.
    func forgetRows(beyond tabCount: Int, keeping holds: (UUID) -> Bool) {
        guard rows.count > tabCount + Self.staleRowAllowance else { return }
        rows = rows.filter { holds($0.key) }
    }
}

extension EnvironmentValues {
    /// The stage a list that moves the selection itself gives its rows, or
    /// nil where each row draws its own selection.
    @Entry var browserSidebarSelectionStage: BrowserSidebarSelectionStage? = nil
}
