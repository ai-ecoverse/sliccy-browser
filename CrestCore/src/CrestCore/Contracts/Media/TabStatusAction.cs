namespace CrestCore.Contracts;

/// Something a tab's status mark offers: a press of the mark, or a row of its
/// menu when it offers several.
[HasVisitor]
public sealed class TabStatusAction {
    #region Static Variables

    public static readonly TabStatusAction Mute = new("mute", SidebarChromeLabel.MuteTab.Text, "speaker.slash");
    public static readonly TabStatusAction Unmute = new("unmute", SidebarChromeLabel.UnmuteTab.Text, "speaker.wave.2");

    /// Shows the tab whose page shares this one.
    public static readonly TabStatusAction GoToSharingTab = new("goToSharingTab", "Go to Sharing Tab", "arrow.forward.square");

    /// Shows the tab this tab's page shares.
    public static readonly TabStatusAction GoToSharedTab = new("goToSharedTab", "Go to Shared Tab", "arrow.forward.square");

    public static readonly TabStatusAction StopSharing = new("stopSharing", MenuLabel.StopSharing.Text, "stop.circle", isDestructive: true);

    public static IReadOnlyList<TabStatusAction> All { get; } = [Mute, Unmute, GoToSharingTab, GoToSharedTab, StopSharing];

    #endregion

    #region Variables

    public string Name { get; }
    [Localized]
    public string Title { get; }
    public string Symbol { get; }
    public bool IsDestructive { get; }

    #endregion

    #region Constructors

    private TabStatusAction(string name, string title, string symbol, bool isDestructive = false) {
        Name = name;
        Title = title;
        Symbol = symbol;
        IsDestructive = isDestructive;
    }

    #endregion

    #region Actions - Lookup

    public static TabStatusAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion
}
