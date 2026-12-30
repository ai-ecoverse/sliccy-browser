import SwiftUI

/// The screen the bar is arranged on, in the window's own coordinates.
struct MobileBarStage: Equatable {
    // MARK: - Variables

    /// All of the screen.
    let frame: CGRect
    /// The part no toolbar of the system's and no camera takes.
    let clear: CGRect
    let layoutDirection: LayoutDirection

    /// The strip the closed iPhone Duo's column stands in: the wider of the
    /// two the clear part leaves at the sides.
    var columnStrip: CGRect {
        let left = clear.minX - frame.minX
        let right = frame.maxX - clear.maxX
        return CGRect(
            x: right >= left ? clear.maxX : frame.minX, y: frame.minY, width: max(left, right), height: frame.height)
    }

    // MARK: - Initializers

    /// The screen around a view that keeps to the safe area.
    init(_ proxy: GeometryProxy, layoutDirection: LayoutDirection) {
        let insets = proxy.safeAreaInsets
        let readsRightToLeft = layoutDirection == .rightToLeft
        let left = readsRightToLeft ? insets.trailing : insets.leading
        let right = readsRightToLeft ? insets.leading : insets.trailing
        clear = proxy.frame(in: .global)
        frame = CGRect(
            x: clear.minX - left, y: clear.minY - insets.top,
            width: clear.width + left + right, height: clear.height + insets.top + insets.bottom)
        self.layoutDirection = layoutDirection
    }
}
