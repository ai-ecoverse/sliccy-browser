import SwiftUI

/// Makes a view of a strip of open tabs a zone of the window's shared carry,
/// as the strip it is drawn in registers it: a list of its chips, an open
/// folder's band, or a closed folder's chip, which a lift aims into.
struct BrowserLayoutStripZone: ViewModifier {
    // MARK: - Types

    /// Where the zone stands and what a lift over it aims at, measured
    /// together so a zone that keeps its place but changes what it takes
    /// registers again.
    private struct Measure: Equatable, Sendable {
        let frame: CGRect
        let target: BrowserSidebarReorderZone.Target
    }

    // MARK: - Variables

    /// What a lift over the view aims at, in the strip that draws it, or
    /// nil where it aims at nothing.
    let target: (BrowserLayoutStripHolder) -> BrowserSidebarReorderZone.Target?
    /// How far the zone stands in from the view's leading end along the
    /// strip, past what a lift over it aims elsewhere.
    var leadingInset: CGFloat = 0
    /// The closed folder the view's chip is, which wears the sidebar's drop
    /// outline while the lift lands inside it.
    var outlinedFolderID: UUID?

    @Environment(\.browserLayoutStripHolder) private var holder
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The registration's own identity.
    @State private var id = UUID()

    // MARK: - Initializers

    /// The list `section` the view's chips stand in.
    static func list(_ section: BrowserSidebarReorderSection) -> Self {
        Self(target: { _ in .section(section) })
    }

    /// The list the open folder `folderID` shows on the view, its band, past
    /// `leadingInset` of its heading.
    static func band(of folderID: UUID, leadingInset: CGFloat) -> Self {
        Self(
            target: { $0.band(of: folderID).map(BrowserSidebarReorderZone.Target.section) }, leadingInset: leadingInset)
    }

    /// The closed folder `folderID`, whose chip takes a lift inside it and
    /// wears the sidebar's drop outline while it would.
    static func folder(_ folderID: UUID) -> Self {
        Self(target: { _ in .folder(folderID) }, outlinedFolderID: folderID)
    }

    /// A view a lift over aims at nothing of its own, which keeps its place
    /// for a zone it may take.
    static var nowhere: Self {
        Self(target: { _ in nil })
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let holder = holder
        let target = holder.flatMap { $0.isActive ? self.target($0) : nil }
        let runsAcross = holder?.arrangement.runsAcross ?? true
        let leadingInset = leadingInset
        let isOutlined = outlinedFolderID.map { holder?.takesInto($0) == true } ?? false
        content
            .overlay {
                if isOutlined {
                    BrowserFolderNestDropHighlight.Outline(cornerRadius: BrowserLayoutPlan.chipRadius)
                        .transition(.opacity)
                }
            }
            .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: isOutlined)
            .onGeometryChange(for: Measure?.self) { proxy in
                guard let target else { return nil }
                let frame = proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
                let inset = min(leadingInset, runsAcross ? frame.width : frame.height)
                return Measure(
                    frame: runsAcross
                        ? CGRect(x: frame.minX + inset, y: frame.minY, width: frame.width - inset, height: frame.height)
                        : CGRect(
                            x: frame.minX, y: frame.minY + inset, width: frame.width, height: frame.height - inset),
                    target: target)
            } action: { measure in
                guard let holder else { return }
                guard let measure, !measure.frame.isEmpty else {
                    holder.state.geometry.removeZone(for: id)
                    return
                }
                holder.state.geometry.register(
                    zone: holder.zone(measure.target, at: measure.frame), for: id, scrollRegionID: holder.id)
            }
            .onDisappear { holder?.state.geometry.removeZone(for: id) }
    }
}
