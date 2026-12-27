import UIKit

/// iOS and iPadOS interaction geometry consumed by shared layout tokens.
enum CrestPlatformLayout {
    static let minimumHitTarget = CrestLayout.touchHitTarget
    static let sidebarRowHeight: CGFloat = 44
    static let buttonHeight: CGFloat = 44
    static let largeButtonHeight: CGFloat = 54

    /// Whether the app lays its windows out right to left. Every frame views
    /// measure still counts from the window's left edge.
    @MainActor static var readsRightToLeft: Bool {
        UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft
    }
}
