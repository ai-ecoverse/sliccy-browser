namespace CrestCore.Contracts;

/// Which page settings and behaviors the platform supports.
internal sealed class PageRules {
    #region Variables

    /// Whether the platform translates whole pages through the system's own
    /// translation, with rules for each language.
    internal bool SupportsTranslation { get; }

    /// Whether Crest checks spelling as a person types in pages, by their
    /// choice.
    internal bool SupportsSpellChecking { get; }

    /// Whether leaving a tab can automatically float its video.
    internal bool SupportsAutomaticPictureInPicture { get; }

    /// Whether the picture-in-picture window has Crest's appearance and can
    /// float when the person leaves the app or switches desktops.
    internal bool UsesCustomPictureInPictureWindow { get; }

    /// Whether Feature Flags offers the WebKit performance settings (background
    /// tab activity and Allow 120 FPS) above the engine's flag list, as the Mac
    /// does when WebKit is the default engine.
    internal bool SupportsPerformanceSettings { get; }

    /// Whether Reader commands require affirmative document facts from the host.
    internal bool RequiresReaderFacts { get; }

    /// Whether the native frame takes responsibility for an adopted popup after
    /// the opener's interface hands it over.
    internal bool TracksOfferedWindowHandoffs { get; }

    /// Whether an element picker opened from a context menu can reach only the main frame.
    internal bool RequiresMainFrameForElementPicker { get; }

    /// Whether a page's link menu opens the link in a tab of the Space the
    /// person picks, as a touch device without Quick Windows does, rather than
    /// in Peek, a split or another Space's Quick Window.
    internal bool OpensMenuLinksInTabs { get; }

    /// Whether the inspector can open directly on its Network panel.
    internal bool OpensInspectorNetworkPanel { get; }

    /// Whether the developer toolbar offers full-page image capture.
    internal bool SupportsFullPageCapture { get; }

    /// Whether the platform can capture the navigation failure view it draws over the page.
    internal bool SupportsFailureCapture { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal PageRules(
        bool supportsTranslation,
        bool supportsSpellChecking,
        bool supportsAutomaticPictureInPicture,
        bool usesCustomPictureInPictureWindow,
        bool supportsPerformanceSettings,
        bool requiresReaderFacts,
        bool tracksOfferedWindowHandoffs,
        bool requiresMainFrameForElementPicker,
        bool opensMenuLinksInTabs,
        bool opensInspectorNetworkPanel,
        bool supportsFullPageCapture,
        bool supportsFailureCapture) {
        SupportsTranslation = supportsTranslation;
        SupportsSpellChecking = supportsSpellChecking;
        SupportsAutomaticPictureInPicture = supportsAutomaticPictureInPicture;
        UsesCustomPictureInPictureWindow = usesCustomPictureInPictureWindow;
        SupportsPerformanceSettings = supportsPerformanceSettings;
        RequiresReaderFacts = requiresReaderFacts;
        TracksOfferedWindowHandoffs = tracksOfferedWindowHandoffs;
        RequiresMainFrameForElementPicker = requiresMainFrameForElementPicker;
        OpensMenuLinksInTabs = opensMenuLinksInTabs;
        OpensInspectorNetworkPanel = opensInspectorNetworkPanel;
        SupportsFullPageCapture = supportsFullPageCapture;
        SupportsFailureCapture = supportsFailureCapture;
    }

    #endregion
}
