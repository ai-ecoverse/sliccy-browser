namespace CrestCore.Contracts;

/// Which tab actions and split view behaviors the platform supports.
internal sealed class TabRules {
    #region Variables

    /// Whether clicking a saved tab's favicon can return it to its saved URL.
    internal bool SupportsFaviconReturnToSavedUrl { get; }

    /// Whether the page of a Split View the pointer moves over can take the
    /// focus.
    internal bool SupportsSplitFocusFollowingPointer { get; }

    /// Whether holding a Most Recent Tab shortcut can show the recent tabs to
    /// switch between.
    internal bool SupportsRecentTabSwitcher { get; }

    /// Whether the core releases explicitly unloaded and archived tab pages
    /// and keeps the state the engine returns for them.
    internal bool ManagesTabPageResidency { get; }

    /// Whether going to a Space shows the tab left there only while it shows
    /// without loading, and otherwise no tab, which the platform draws as the
    /// Start Page. A platform that doesn't goes to the tab left there, or to
    /// the Space's fallback tab.
    internal bool OpensSpacesWithoutLoading { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal TabRules(
        bool supportsFaviconReturnToSavedUrl,
        bool supportsSplitFocusFollowingPointer,
        bool supportsRecentTabSwitcher,
        bool managesTabPageResidency,
        bool opensSpacesWithoutLoading) {
        SupportsFaviconReturnToSavedUrl = supportsFaviconReturnToSavedUrl;
        SupportsSplitFocusFollowingPointer = supportsSplitFocusFollowingPointer;
        SupportsRecentTabSwitcher = supportsRecentTabSwitcher;
        ManagesTabPageResidency = managesTabPageResidency;
        OpensSpacesWithoutLoading = opensSpacesWithoutLoading;
    }

    #endregion
}
