import SwiftUI

/// The fold of a display held partly closed, as iPhone Duo can be, where it
/// divides the window into two halves: side by side while the device is held
/// like a book, or one over the other while it stands like a laptop.
///
/// The sidebar and the pages keep to one half or the other while it lasts. The
/// system says where the fold is and how much room around it to leave; nothing
/// laid out around it is saved, so opening the device flat brings back the
/// layout the person chose.
struct MobileBrowserFold: Equatable, Sendable {
    // MARK: - Variables

    /// The fold with the clearance the system keeps around it, in the global
    /// coordinate space.
    let frame: CGRect

    /// Whether the fold runs across the window, dividing it into an upper and a
    /// lower half, rather than down it.
    var runsAcross: Bool { frame.width > frame.height }

    // MARK: - Actions - Reading

    /// The fold dividing the view `proxy` measures, down it or across it, or
    /// nil while the display is flat or has no fold.
    static func dividing(_ proxy: GeometryProxy) -> MobileBrowserFold? {
        #if canImport(SwiftUICore, _version: 8.0.85) && !os(visionOS)
            if #available(iOS 27.1, *) {
                let origin = proxy.frame(in: .global).origin
                return
                    proxy
                    .reservedRegions(kind: .division, layoutDirectionBehavior: .fixed)
                    .first { $0.isActive && $0.frame.size != .zero }
                    .map { MobileBrowserFold(frame: $0.frame.offsetBy(dx: origin.x, dy: origin.y)) }
            }
        #endif
        return nil
    }

    /// Whether the display `proxy` measures can fold at all, flat or not.
    static func isFoldable(_ proxy: GeometryProxy) -> Bool {
        #if canImport(SwiftUICore, _version: 8.0.85) && !os(visionOS)
            if #available(iOS 27.1, *) {
                return !proxy.reservedRegions(kind: .division, options: .includeInactive).isEmpty
            }
        #endif
        return false
    }

    // MARK: - Actions - Layout

    /// Where an upright fold crosses `container`, a global frame, measured from
    /// the container's leading edge in `direction`, or nil for one that runs
    /// across.
    func columnSpan(
        across container: CGRect,
        direction: LayoutDirection
    ) -> ClosedRange<CGFloat>? {
        guard !runsAcross else { return nil }
        let lower = frame.minX - container.minX
        let upper = frame.maxX - container.minX
        guard direction == .rightToLeft else { return lower...upper }
        return (container.width - upper)...(container.width - lower)
    }

    /// Where a fold that runs across crosses `container`, a global frame,
    /// measured from the container's top, or nil for an upright one.
    func rowSpan(down container: CGRect) -> ClosedRange<CGFloat>? {
        guard runsAcross else { return nil }
        return (frame.minY - container.minY)...(frame.maxY - container.minY)
    }

    /// Column fractions for `memberCount` pages across `container` that put
    /// the boundary nearest the middle in the fold: as many pages before it as
    /// after, the extra one going first. Nil where the pages keep their own, as
    /// they do over or under a fold that runs across.
    func columnFractions(
        memberCount: Int,
        across container: CGRect,
        direction: LayoutDirection,
        gap: CGFloat
    ) -> [Double]? {
        guard memberCount > 1, let middle = columnSpan(across: container, direction: direction) else { return nil }
        let foldCenter = (middle.lowerBound + middle.upperBound) / 2
        let available = container.width - gap * CGFloat(memberCount - 1)
        guard available > 0, foldCenter > 0, foldCenter < container.width else { return nil }

        let leadingCount = (memberCount + 1) / 2
        let trailingCount = memberCount - leadingCount
        let leadingWidth = foldCenter - gap / 2 - gap * CGFloat(leadingCount - 1)
        let trailingWidth = available - leadingWidth
        guard leadingWidth > 0, trailingWidth > 0 else { return nil }

        let leading = Array(
            repeating: Double(leadingWidth / CGFloat(leadingCount) / available),
            count: leadingCount
        )
        let trailing = Array(
            repeating: Double(trailingWidth / CGFloat(trailingCount) / available),
            count: trailingCount
        )
        return leading + trailing
    }
}

extension EnvironmentValues {
    /// The fold dividing the window, while there is one.
    @Entry var mobileBrowserFold: MobileBrowserFold?
}
