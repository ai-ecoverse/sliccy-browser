import SwiftUI

/// Semantic colors for Crest-authored chrome. Space identity colors remain data-driven.
enum CrestColor {
    static let selection = Color.primary.opacity(CrestOpacity.selection)
    static let chromeSurface = Color.primary.opacity(CrestOpacity.chromeSurface)
    /// The place a lifted tile would land in, half as strong as a tile's own
    /// fill.
    static let quietChromeSurface = Color.primary.opacity(CrestOpacity.quietChromeSurface)
    static let hover = Color.primary.opacity(CrestOpacity.hover)
    static let subtleBorder = Color.primary.opacity(CrestOpacity.border)
    static let selectedBorder = Color.primary.opacity(CrestOpacity.selectedBorder)
    /// The outline round a group that holds the shown tab, such as a split.
    static let shownGroupBorder = Color.primary.opacity(CrestOpacity.shownGroupBorder)
    /// The lift a selected tab on dark glass takes toward white.
    static let darkSelectionLift = Color.white.opacity(CrestOpacity.darkSelectionLift)
    /// The edge a selected tab on dark glass wears, where the standard
    /// hairline disappears into a dark sidebar.
    static let darkSelectionBorder = Color.white.opacity(CrestOpacity.darkSelectionBorder)
    static let dropIndicator = CrestBrandPalette.paper.opacity(CrestOpacity.dropIndicator)
    static let textPrimary = Color.primary
    static let textSecondary = Color.secondary

    /// The platform's own window background, under a Space's colors.
    #if os(macOS)
        static let windowBackground = Color(nsColor: .windowBackgroundColor)
    #else
        static let windowBackground = Color(uiColor: .systemBackground)
    #endif

    // MARK: - Status

    // The core's status tones: the house tinctures ember, gold and sage,
    // darkened in light and lifted in dark until each reads as text at 4.5:1 or
    // more on the window, form, grouped-list and paper surfaces Crest draws in
    // either appearance.

    /// Something failed, was refused or is unsafe.
    static let danger = status(.danger)
    /// Something needs the person: a decision, a fix, or a caution to read.
    static let warning = status(.warning)
    /// Something is settled and fine: allowed, secure, ready.
    static let success = status(.success)
    /// The wash under a row or tag that needs the person.
    static let warningFill = warning.opacity(CrestOpacity.statusFill)
    /// The wash under a row or tag that failed or was refused.
    static let dangerFill = danger.opacity(CrestOpacity.statusFill)

    private static func status(_ tone: StatusTone) -> Color {
        CrestPlatformDynamicColor.make(light: tone.light, dark: tone.dark)
    }
}
