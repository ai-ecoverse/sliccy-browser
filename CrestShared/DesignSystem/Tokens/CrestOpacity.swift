/// Shared opacity roles for custom interaction and accessibility states, from
/// the core's `DesignOpacity`, which says what each is for. A new role starts
/// there.
enum CrestOpacity {
    static let dropIndicator = DesignOpacity.dropIndicator.alpha
    static let hover = DesignOpacity.hover.alpha
    static let selection = DesignOpacity.selection.alpha
    static let selectedBorder = DesignOpacity.selectionBorder.alpha
    static let interactionSelectionShadow = DesignOpacity.selectionShadow.alpha
    static let paperShadow = DesignOpacity.controlShadow.alpha
    static let selectedTabPaper = DesignOpacity.selectedTabPaper.alpha
    static let selectedPinTint = DesignOpacity.selectedPinTint.alpha
    static let darkSelectionLift = DesignOpacity.darkSelectionLift.alpha
    static let darkSelectionBorder = DesignOpacity.darkSelectionBorder.alpha
    static let chromeSurface = DesignOpacity.chromeSurface.alpha
    static let quietChromeSurface = DesignOpacity.quietChromeSurface.alpha
    static let border = DesignOpacity.border.alpha
    static let shownGroupBorder = DesignOpacity.shownGroupBorder.alpha
    static let splitDivider = DesignOpacity.splitDivider.alpha
    static let windowOutline = DesignOpacity.windowOutline.alpha
    static let scrim = DesignOpacity.scrim.alpha
    static let cardPileShade = DesignOpacity.cardPileShade.alpha
    static let dropSlot = DesignOpacity.dropSlot.alpha
    static let unloadedTab = DesignOpacity.unloadedTab.alpha
    static let folderWash = DesignOpacity.folderWash.alpha
    static let folderBorder = DesignOpacity.folderBorder.alpha
    static let peekScrim = DesignOpacity.peekScrim.alpha
    static let peekBorder = DesignOpacity.peekBorder.alpha
    static let progressTrack = DesignOpacity.progressTrack.alpha
    static let disabledGlyph = DesignOpacity.disabled.alpha
    static let disabledControl = DesignOpacity.disabledControl.alpha
    static let statusSurface = DesignOpacity.statusSurface.alpha
    static let prominentStatusSurface = DesignOpacity.prominentStatusSurface.alpha
    static let statusFill = DesignOpacity.statusFill.alpha
}
