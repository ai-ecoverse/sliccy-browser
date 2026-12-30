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

    /// Whether closing the last tab closes its window. A window of an iPhone
    /// or iPad stays, since the system closes those.
    internal bool ClosesWindowWithLastTab { get; }

    /// How many of the tabs a launch reopens load at once, so the page the
    /// person sees loads first and the rest follow without a rush for memory.
    internal int TabsReopenedAtOnce { get; }

    /// Whether the platform asks before it reopens pages after a launch that
    /// ended while it reopened them. One that doesn't loads only the tab each
    /// window shows then, and none once launches keep ending early.
    internal bool AsksToReopenPages { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal TabRules(
        bool supportsFaviconReturnToSavedUrl,
        bool supportsSplitFocusFollowingPointer,
        bool supportsRecentTabSwitcher,
        bool managesTabPageResidency,
        bool opensSpacesWithoutLoading,
        bool closesWindowWithLastTab,
        int tabsReopenedAtOnce,
        bool asksToReopenPages) {
        SupportsFaviconReturnToSavedUrl = supportsFaviconReturnToSavedUrl;
        SupportsSplitFocusFollowingPointer = supportsSplitFocusFollowingPointer;
        SupportsRecentTabSwitcher = supportsRecentTabSwitcher;
        ManagesTabPageResidency = managesTabPageResidency;
        OpensSpacesWithoutLoading = opensSpacesWithoutLoading;
        ClosesWindowWithLastTab = closesWindowWithLastTab;
        TabsReopenedAtOnce = tabsReopenedAtOnce;
        AsksToReopenPages = asksToReopenPages;
    }

    #endregion
}
