import CoreGraphics

/// Shared spacing increments for Crest-authored chrome and content, from the
/// core's `DesignSpacing`.
enum CrestSpacing {
    static let extraExtraSmall = CGFloat(DesignSpacing.extraExtraSmall.points)
    static let extraSmall = CGFloat(DesignSpacing.extraSmall.points)
    static let small = CGFloat(DesignSpacing.small.points)
    static let medium = CGFloat(DesignSpacing.medium.points)
    static let large = CGFloat(DesignSpacing.large.points)
    static let extraLarge = CGFloat(DesignSpacing.extraLarge.points)
    static let extraExtraLarge = CGFloat(DesignSpacing.extraExtraLarge.points)
    static let section = CGFloat(DesignSpacing.section.points)
}
