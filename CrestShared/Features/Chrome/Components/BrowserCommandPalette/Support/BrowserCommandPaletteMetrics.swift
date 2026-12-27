import CoreGraphics

enum BrowserCommandPaletteMetrics {
    static let maximumResultAreaHeight: CGFloat = 390
    static let resultOuterPadding: CGFloat = 28
    static let resultRowHeight: CGFloat = 54
    static let resultRowSpacing: CGFloat = 6
    static let resultHeaderHeight: CGFloat = 17
    static let resultSectionSpacing = CrestSpacing.large

    static let overlayCardPadding = CrestSpacing.extraExtraLarge
    static var overlayReservedHeight: CGFloat {
        (overlayCardPadding * 2)
            + searchFieldMinimumHeight
            + CrestLayout.hairline
    }
    static let minimumOverlayResultHeight: CGFloat = 82
    /// The room a palette grown out of an address field keeps from the edges
    /// of the space it lies in.
    static let fieldRegionMargin = CrestSpacing.small
    /// The least room a palette rising to the top of the screen keeps there,
    /// where the safe area leaves less, as a Peek does.
    static let fieldRegionTopMargin: CGFloat = 10
    static let maximumCardWidth: CGFloat = 720
    static let cardCornerRadius: CGFloat = 26

    static let searchFieldMinimumHeight: CGFloat = 68

    static let resultContentPadding: CGFloat = 14
    /// The narrowest results whose rows say in words what pressing one does.
    /// Narrower ones leave that room to the titles.
    static let wordedActionMinimumWidth: CGFloat = 340
    /// The least height of the row of search provider chips beside the field,
    /// which a larger text size makes taller.
    static let providerChipRowHeight: CGFloat = 44
    /// A provider's logo in a chip, and the neutral plate it sits on so it
    /// reads on any brand tint.
    static let chipIconSize: CGFloat = 14
    static let chipIconPlateSize: CGFloat = 20
    static let resultHeaderSpacing: CGFloat = 6

    static let selectedRowOpacity = DesignOpacity.paletteAccent.alpha
    static let selectedRowBorderOpacity = DesignOpacity.paletteAccentBorder.alpha
    static let restingRowOpacity = DesignOpacity.paletteRow.alpha

    static let rowIconContainerSize: CGFloat = 34
    static let rowFaviconSize: CGFloat = 20
    static let rowSymbolPointSize: CGFloat = 16
    static let intentSymbolPointSize: CGFloat = 18
    static let rowIconBackgroundOpacity = 0.08

    static let scrimOpacity = 0.18
}
