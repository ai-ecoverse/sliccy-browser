namespace CrestCore.Contracts;

/// What the command palette accepts and where it opens addresses.
internal sealed class PaletteRules {
    #region Variables

    /// Whether the palette offers the address a person copied when it opens,
    /// which a person turns on or off, where the platform reads its pasteboard
    /// as the palette opens.
    internal bool SupportsPasteAndGo { get; }

    /// Whether the palette can open an address in a Quick Window.
    internal bool OffersQuickWindowOpening { get; }

    /// Whether the palette can open an address in a split beside the current
    /// tab.
    internal bool OffersSplitOpening { get; }

    /// Whether the host offers a foreground or background alternate without a source tab.
    internal bool OffersTabOpeningWithoutSource { get; }

    /// Whether the host's Settings presenter can open the expanded Appearance page directly.
    internal bool OffersExpandedAppearanceSettings { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal PaletteRules(bool supportsPasteAndGo, bool offersQuickWindowOpening, bool offersSplitOpening,
        bool offersTabOpeningWithoutSource = false, bool offersExpandedAppearanceSettings = false) {
        SupportsPasteAndGo = supportsPasteAndGo;
        OffersQuickWindowOpening = offersQuickWindowOpening;
        OffersSplitOpening = offersSplitOpening;
        OffersTabOpeningWithoutSource = offersTabOpeningWithoutSource;
        OffersExpandedAppearanceSettings = offersExpandedAppearanceSettings;
    }

    #endregion
}
