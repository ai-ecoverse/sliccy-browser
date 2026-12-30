namespace CrestCore.Contracts;

/// What a sidebar widget shows. The software update is mandatory where the
/// updater runs. Media contributes one card per document and can be turned
/// off. A kind travels as its index in `All`, so `All` is append-only.
public sealed class SidebarWidgetKind {
    #region Static Variables

    public static readonly SidebarWidgetKind SoftwareUpdate = new(name: "crest.software-update", title: "Software Update",
        cardLabel: "Crest software update", symbol: "arrow.down.app", order: 100, preference: null);

    public static readonly SidebarWidgetKind NowPlaying = new(name: "crest.now-playing", title: "Now Playing",
        cardLabel: "Now Playing", symbol: "music.note", order: 200, preference: AppPreferenceSwitch.ShowsNowPlaying);

    public static IReadOnlyList<SidebarWidgetKind> All { get; } = [SoftwareUpdate, NowPlaying];

    #endregion

    #region Variables

    public string Name { get; }

    /// What a control that opens the widget's card is called.
    [Localized]
    public string Title { get; }

    /// What assistive technologies call the card itself.
    [Localized]
    public string CardLabel { get; }

    /// The SF Symbol that stands for the widget where it has no artwork.
    public string Symbol { get; }

    /// Where the kind's cards stand in the deck, lowest first.
    internal int Order { get; }

    /// The switch that turns the kind off, or null for one that always shows.
    private readonly AppPreferenceSwitch? preference;

    #endregion

    #region Constructors

    private SidebarWidgetKind(string name, string title, string cardLabel, string symbol, int order,
        AppPreferenceSwitch? preference) {
        Name = name;
        Title = title;
        CardLabel = cardLabel;
        Symbol = symbol;
        Order = order;
        this.preference = preference;
    }

    #endregion

    #region Actions - Lookup

    public static SidebarWidgetKind? Named(string? name) => All.FirstOrDefault(kind => kind.Name == name);

    #endregion

    #region Actions - Visibility

    internal bool IsEnabled(AppPreferences preferences) => preference?.IsOn(preferences) ?? true;

    #endregion
}
