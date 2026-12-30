import CoreGraphics

/// Cross-feature geometry that represents an interaction contract.
enum CrestLayout {
    static let hairline = CGFloat(DesignLayout.hairline.points)
    static let focusRing = CGFloat(DesignLayout.focusRing.points)
    /// Default drawn diameter for stand-alone Liquid Glass icon controls.
    static let glassIconButtonDiameter = CGFloat(DesignLayout.glassIconButton.points)
    static let reloadQuarterTurn: CGFloat = 90
    static let pinnedAccentBorderWidth = CGFloat(DesignLayout.pinnedAccentBorderWidth.points)

    /// The least a control gives a pointer to land on.
    static let pointerHitTarget = CGFloat(DesignLayout.pointerHitTarget.points)
    /// The least a control gives a finger to land on.
    static let touchHitTarget = CGFloat(DesignLayout.touchHitTarget.points)
    /// The hit target of the platform's own input. A view the shell's
    /// capabilities reach takes `BrowserInteractionCapabilities.minimumHitTarget`
    /// instead, which follows the input the shell accepts.
    static let minimumHitTarget = CrestPlatformLayout.minimumHitTarget
    static let sidebarRowHeight = CrestPlatformLayout.sidebarRowHeight
}
