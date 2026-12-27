import SwiftUI

/// Makes a view of a strip of open tabs a row of the window's shared carry,
/// as the strip it is drawn in registers it: it measures itself as the row
/// its source stands for, hides while it is carried and until the landing
/// that brings it reveals it, and lifts its source as the pointer pulls it.
/// A folder's band registers the folder while its heading lifts it; a
/// split's tab registers inside the split, which lifts whole.
struct BrowserLayoutStripRow: ViewModifier {
    // MARK: - Types

    /// Measures the view as the row `source` stands for, while the strip
    /// takes part in the carry, and lets the registration go as it leaves.
    private struct Measured: ViewModifier {
        /// Where the row stands and what it stands for, measured together so
        /// a row that keeps its place but moves between lists registers
        /// again.
        struct Measure: Equatable, Sendable {
            let frame: CGRect
            let source: BrowserLayoutStripHolder.Source
        }

        let holder: BrowserLayoutStripHolder
        let source: BrowserLayoutStripHolder.Source
        let identity: UUID

        @Environment(\.browserSidebarWindowDrop) private var windowDrop

        func body(content: Content) -> some View {
            let state = holder.state
            let id = source.item.id
            let hides = holder.hides(id)
            let measured = holder.isActive ? source : nil
            content
                .onGeometryChange(for: Measure?.self) { proxy in
                    measured.map { Measure(frame: proxy.frame(in: BrowserSidebarReorderSpace.globalSpace), source: $0) }
                } action: { measure in
                    guard let measure else {
                        state.geometry.removeRow(id, owner: identity)
                        return
                    }
                    // A carried row's frame follows nothing the core reads.
                    guard !state.isLifted(measure.source.item.id) else { return }
                    let row = state.geometry.register(
                        row: holder.row(measure.source, at: measure.frame), owner: identity, scrollRegionID: holder.id)
                    // A window torn off with this tab stands where the
                    // pointer holds its chip.
                    windowDrop?.didMeasureRow(row)
                }
                .onChange(of: id) { oldID, _ in state.geometry.removeRow(oldID, owner: identity) }
                .onDisappear { state.geometry.removeRow(id, owner: identity) }
                .opacity(hides ? 0 : 1)
                .animation(nil, value: hides)
                .modifier(
                    BrowserSidebarLandingReadinessObserver(
                        landingRevealID: holder.isActive ? state.landing.revealID(for: source.item) : nil,
                        state: state)
                )
        }
    }

    // MARK: - Variables

    /// What the view stands for, in the strip that draws it.
    let source: (BrowserLayoutStripHolder) -> BrowserLayoutStripHolder.Source?
    /// Whether the view measures itself as its row.
    let registers: Bool
    /// Whether pulling the view lifts its source.
    let lifts: Bool

    @Environment(\.browserLayoutStripHolder) private var holder
    /// The registration's own identity, so a row that moves between lists
    /// names which of its two views is leaving.
    @State private var identity = UUID()

    // MARK: - Initializers

    /// The chip of `row`, which measures itself and lifts it.
    static func chip(_ row: SidebarRow) -> Self {
        Self(source: { $0.source(of: row) }, registers: true, lifts: true)
    }

    /// The band of the folder `row`, which measures itself as the folder;
    /// its heading lifts it.
    static func band(_ row: SidebarRow) -> Self {
        Self(source: { $0.source(of: row) }, registers: true, lifts: false)
    }

    /// The heading of the folder `row`, which lifts it.
    static func heading(_ row: SidebarRow) -> Self {
        Self(source: { $0.source(of: row) }, registers: false, lifts: true)
    }

    /// The segment of the tab `tabID` inside a split, which measures itself
    /// inside the split's row.
    static func member(_ tabID: UUID) -> Self {
        Self(source: { $0.source(ofTab: tabID) }, registers: true, lifts: false)
    }

    // MARK: - Actions - Presentation

    @ViewBuilder func body(content: Content) -> some View {
        if let holder, let source = source(holder) {
            let measured = content.modifier(Measured(holder: holder, source: source, identity: identity))
            if !registers {
                content.browserSidebarReorderSource(
                    item: source.item, section: source.section, reorder: holder.reorder,
                    parentItemID: source.parentItemID, registersContainer: false, isEnabled: holder.isActive)
            } else if lifts {
                measured.browserSidebarReorderSource(
                    item: source.item, section: source.section, reorder: holder.reorder,
                    parentItemID: source.parentItemID, registersContainer: false, isEnabled: holder.isActive)
            } else {
                measured
            }
        } else {
            content
        }
    }
}
