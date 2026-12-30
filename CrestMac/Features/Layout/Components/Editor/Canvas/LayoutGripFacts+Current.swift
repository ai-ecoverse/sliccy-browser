import SwiftUI

extension LayoutGripFacts {
    // MARK: - Static Variables

    /// How the grip that moves a group whole draws in the layout editor, and
    /// what takes a press round it there.
    @MainActor static var current: LayoutGripFacts {
        let handle = BrowserLayoutEditorRegionHandle.hitRect(along: .top, at: .zero)
        return LayoutGripFacts(
            ringLine: Double(BrowserLayoutEditorCanvas.ringLine),
            thickness: Double(BrowserLayoutEditorGrabber.hoverThickness),
            length: Double(BrowserLayoutEditorGrip.length), least: Double(BrowserLayoutEditorGrip.least), reach: 4,
            clearance: Double(BrowserLayoutEditorCanvas.handleClearance),
            plateInset: Double(BrowserLayoutEditorCanvas.plateInset),
            grabberReach: Double(BrowserLayoutEditorGrip.reach), handleLength: Double(handle.width),
            handleDepth: Double(handle.height),
            cornerHandle: Double(BrowserLayoutEditorCornerHandle.hitRect(at: .zero).width),
            badge: Double(BrowserLayoutEditorRemoveBadge.size),
            badgeReach: Double(BrowserLayoutEditorCanvas.badgeReach))
    }
}
