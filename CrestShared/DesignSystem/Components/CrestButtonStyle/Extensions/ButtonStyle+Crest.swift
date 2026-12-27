import SwiftUI

extension ButtonStyle where Self == CrestButtonStyle {
    static var crestPrimary: CrestButtonStyle {
        CrestButtonStyle(role: .primary)
    }

    static var crestSecondary: CrestButtonStyle {
        CrestButtonStyle(role: .secondary)
    }

    static var crestTertiary: CrestButtonStyle {
        CrestButtonStyle(role: .tertiary)
    }

    static var crestDestructive: CrestButtonStyle {
        CrestButtonStyle(role: .destructive)
    }

    static func crestDestructive(tint: Color) -> CrestButtonStyle {
        CrestButtonStyle(role: .destructive, tint: tint)
    }

    static func crestIcon(
        tint: Color? = nil,
        diameter: CGFloat = CrestButtonMetrics.iconDiameter,
        isProminent: Bool = false
    ) -> CrestButtonStyle {
        CrestButtonStyle(
            role: .icon(diameter: diameter, isProminent: isProminent),
            tint: tint
        )
    }
}
