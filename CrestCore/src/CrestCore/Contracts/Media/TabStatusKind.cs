namespace CrestCore.Contracts;

/// Something a tab's page is doing that the tab wears a mark for while it
/// lasts: what the mark says, its symbol, and what it offers, in the order its
/// menu lists them. `All` is the order a row draws the marks in, and the order
/// a pinned tile picks its one badge from.
[HasVisitor]
public sealed class TabStatusKind {
    #region Static Variables

    /// Another page shows this tab.
    public static readonly TabStatusKind Shared = new("shared", SidebarChromeLabel.SharedTab.Text, SitePermission.ScreenSharing.Symbol,
        [TabStatusAction.GoToSharingTab, TabStatusAction.StopSharing]);

    /// The tab's page shows another tab.
    public static readonly TabStatusKind Sharing = new("sharing", SidebarChromeLabel.SharingTab.Text, "rectangle.on.rectangle",
        [TabStatusAction.GoToSharedTab, TabStatusAction.StopSharing]);

    /// The page still plays, with its sound muted.
    public static readonly TabStatusKind Muted = new("muted", SidebarChromeLabel.MutedAudio.Text, "speaker.slash.fill",
        [TabStatusAction.Unmute]);

    /// The page plays sound someone can hear.
    public static readonly TabStatusKind Playing = new("playing", SidebarChromeLabel.PlayingAudio.Text, "speaker.wave.2.fill",
        [TabStatusAction.Mute]);

    public static IReadOnlyList<TabStatusKind> All { get; } = [Shared, Sharing, Muted, Playing];

    #endregion

    #region Variables

    public string Name { get; }
    [Localized]
    public string Title { get; }
    public string Symbol { get; }
    public IReadOnlyList<TabStatusAction> Actions { get; }

    #endregion

    #region Constructors

    private TabStatusKind(string name, string title, string symbol, IReadOnlyList<TabStatusAction> actions) {
        Name = name;
        Title = title;
        Symbol = symbol;
        Actions = actions;
    }

    #endregion

    #region Actions - Lookup

    public static TabStatusKind? Named(string? name) => All.FirstOrDefault(kind => kind.Name == name);

    #endregion
}
