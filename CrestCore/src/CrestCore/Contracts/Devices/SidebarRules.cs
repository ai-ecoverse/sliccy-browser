namespace CrestCore.Contracts;

/// How the sidebar appears and what it can show.
internal sealed class SidebarRules {
    #region Variables

    /// Whether a narrow window may float its sidebar over the page instead of
    /// showing the full-screen tab viewer.
    internal bool SupportsCompactFloating { get; }

    /// Whether Settings uses the core-owned widget preferences.
    internal bool UsesCoreWidgetPreferences { get; }

    /// Whether a shortcut that moves the window to another Space shows a hidden
    /// sidebar for a moment, by choice. iPhone and iPad have no hidden sidebar
    /// to show.
    internal bool RevealsOnSpaceShortcut { get; }

    /// Whether the person chooses how round tabs, pins and the sidebar's other
    /// rows are. Windows draws its rows at one radius.
    internal bool ShapesCorners { get; }

    /// Whether a finger holding a sidebar row previews it as the pointer
    /// resting on it does, so Appearance names the group Previews rather than
    /// Preview hover.
    internal bool HoldsToPreviewTabs { get; }

    /// Whether a split may show as one row that holds its tabs side by side, so
    /// Appearance offers Compact Splits. Elsewhere a split's tabs are listed
    /// under its header.
    internal bool ShowsSplitsInOneRow { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal SidebarRules(
        bool supportsCompactFloating,
        bool usesCoreWidgetPreferences,
        bool revealsOnSpaceShortcut,
        bool shapesCorners,
        bool holdsToPreviewTabs,
        bool showsSplitsInOneRow) {
        SupportsCompactFloating = supportsCompactFloating;
        UsesCoreWidgetPreferences = usesCoreWidgetPreferences;
        RevealsOnSpaceShortcut = revealsOnSpaceShortcut;
        ShapesCorners = shapesCorners;
        HoldsToPreviewTabs = holdsToPreviewTabs;
        ShowsSplitsInOneRow = showsSplitsInOneRow;
    }

    #endregion
}
