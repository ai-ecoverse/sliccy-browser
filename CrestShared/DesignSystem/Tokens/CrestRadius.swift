import CoreGraphics

/// Controlled corner radii, from a compact control to a panel, from the core's
/// `DesignRadius`.
enum CrestRadius {
    static let compact = CGFloat(DesignRadius.compact.points)
    static let control = CGFloat(DesignRadius.control.points)
    static let card = CGFloat(DesignRadius.card.points)
    static let panel = CGFloat(DesignRadius.panel.points)
}
