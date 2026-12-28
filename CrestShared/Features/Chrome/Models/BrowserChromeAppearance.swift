import SwiftUI

/// App-wide chrome choices. Presentation never changes browsing ownership.
///
/// The device's border and sidebar side live in ``BrowserDeviceAppearanceStore``
/// and reach a view by Observation, never through a window's environment, which
/// carries only the window's own corner. A view reads only what it draws: one
/// that places the sidebar reads the store's side, one that only asks whether
/// pages have a frame reads ``BrowserDeviceAppearanceStore/isBorderless``, and
/// the page frames build this with ``device(_:windowCornerRadius:)``. A drag of
/// the border width so re-renders the frames alone, not the windows around
/// them.
struct BrowserChromeAppearance: Equatable {
    var sidebarOnRight = false
    var borderWidth = AppearanceNumber.windowBorderWidth.standard
    /// The radius of the rounded corners of the window the page sits in. A
    /// full-screen window has none, and only the Mac measures its window.
    var windowCornerRadius: CGFloat?

    init(
        sidebarOnRight: Bool = false, borderWidth: Double = AppearanceNumber.windowBorderWidth.standard,
        windowCornerRadius: CGFloat? = nil
    ) {
        self.sidebarOnRight = sidebarOnRight
        self.borderWidth = borderWidth
        self.windowCornerRadius = windowCornerRadius
    }

    /// The device's choices in a window whose corners have
    /// `windowCornerRadius`. Building it in a view's body tracks the border
    /// width and the sidebar side, as a page frame should.
    @MainActor
    static func device(
        _ store: BrowserDeviceAppearanceStore = .shared, windowCornerRadius: CGFloat?
    ) -> Self {
        Self(
            sidebarOnRight: store.sidebarOnRight, borderWidth: store.windowBorderWidth,
            windowCornerRadius: windowCornerRadius)
    }

    var frameWidth: CGFloat { CGFloat(AppearanceNumber.windowBorderWidth.bounded(borderWidth)) }
    var borderless: Bool { frameWidth == 0 }
    var seamWidth: CGFloat {
        BrowserChromeLayout.pageBrandSeamWidth * frameWidth / CGFloat(AppearanceNumber.windowBorderWidth.standard)
    }
    var pageCornerRadius: CGFloat { borderless ? 0 : framedPageCornerRadius }

    /// The corner of a page inside the frame. It is concentric with the
    /// window's corner, so the frame keeps its width around the corner rather
    /// than pinching there; without a window corner to follow, the page keeps
    /// Crest's own radius.
    var framedPageCornerRadius: CGFloat {
        guard let windowCornerRadius else { return BrowserChromeLayout.pageCornerRadius }
        return max(0, windowCornerRadius - frameWidth)
    }

    /// The window's corner radius, read from the container corner insets of a
    /// view that reaches the bottom of the window. The bottom corners stand for
    /// the window: the top leading one also makes room for the window controls.
    @available(macOS 26, *)
    static func windowCornerRadius(from insets: RectangleCornerInsets) -> CGFloat? {
        let radius = max(
            min(insets.bottomLeading.width, insets.bottomLeading.height),
            min(insets.bottomTrailing.width, insets.bottomTrailing.height)
        )
        return radius > 0 ? radius : nil
    }

    func sidebarEdge(in direction: LayoutDirection) -> HorizontalEdge {
        Self.sidebarEdge(onRight: sidebarOnRight, in: direction)
    }

    /// The edge a sidebar on the right, or on the left, takes in `direction`.
    /// The Mac's window layout counts its sides from the leading edge, so its
    /// sidebar crosses the window with the reading direction.
    static func sidebarEdge(onRight: Bool, in direction: LayoutDirection) -> HorizontalEdge {
        #if os(macOS)
            onRight ? .trailing : .leading
        #else
            onRight == (direction == .leftToRight) ? .trailing : .leading
        #endif
    }

    static func contentInsets(for rect: CGRect, in size: CGSize, direction: LayoutDirection) -> EdgeInsets {
        let left = max(0, rect.minX)
        let right = max(0, size.width - rect.maxX)
        return EdgeInsets(
            top: max(0, rect.minY),
            leading: direction == .leftToRight ? left : right,
            bottom: max(0, size.height - rect.maxY),
            trailing: direction == .leftToRight ? right : left
        )
    }

    /// Where to lay out a view so it lands on `frame`, a frame read from
    /// geometry in a container `width` wide. Geometry reads stay physical in
    /// a right-to-left layout, while placement there is mirrored.
    static func placementFrame(for frame: CGRect, in width: CGFloat, direction: LayoutDirection) -> CGRect {
        guard direction == .rightToLeft else { return frame }
        return CGRect(x: width - frame.maxX, y: frame.minY, width: frame.width, height: frame.height)
    }

    /// The frame round a page. A `docked` sidebar stands beside it at `edge`,
    /// or at the one the person chose for every sidebar.
    func pageInsets(docked: Bool, at edge: HorizontalEdge? = nil, direction: LayoutDirection) -> EdgeInsets {
        guard !borderless else { return EdgeInsets() }
        let edge = edge ?? sidebarEdge(in: direction)
        return EdgeInsets(
            top: frameWidth,
            leading: docked && edge == .leading ? 0 : frameWidth,
            bottom: frameWidth,
            trailing: docked && edge == .trailing ? 0 : frameWidth
        )
    }
}

@MainActor
enum BrowserChromeAppearancePreference {
    static let defaults = defaults(for: .current)

    static func defaults(for environment: BrowserLaunchEnvironment) -> UserDefaults {
        environment.deviceDefaults
    }
}

extension EnvironmentValues {
    /// The radius of the rounded corners of the window a view is in, which a
    /// framed page follows on Mac. A full-screen window has none, and only the
    /// Mac measures its window.
    @Entry var browserWindowCornerRadius: CGFloat? = nil
    /// The edge the window's own layout keeps its sidebar to, or nil for the
    /// one the person chose for every sidebar.
    @Entry var browserSidebarEdge: HorizontalEdge? = nil

    /// How far below the top of the window a view is in the window's own
    /// buttons are centred, as AppKit lays them out, which the bars beside
    /// them share. Nil where the window shows none: in full screen, until the
    /// window has laid them out, and off the Mac.
    @Entry var browserWindowControlsCenterY: CGFloat? = nil
}
