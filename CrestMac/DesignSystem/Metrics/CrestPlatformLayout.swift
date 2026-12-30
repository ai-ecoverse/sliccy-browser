import AppKit

/// macOS interaction geometry consumed by the shared semantic layout tokens.
enum CrestPlatformLayout {
    static let minimumHitTarget = CrestLayout.pointerHitTarget
    static let sidebarRowHeight = CGFloat(DesignLayout.sidebarRowHeight.points)
    static let buttonHeight: CGFloat = 34
    static let largeButtonHeight: CGFloat = 50

    /// Whether the app lays its windows out right to left. Every frame views
    /// measure still counts from the window's left edge.
    @MainActor static var readsRightToLeft: Bool {
        NSApp.userInterfaceLayoutDirection == .rightToLeft
    }
}
