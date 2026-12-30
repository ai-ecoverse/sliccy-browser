namespace CrestCore.Contracts;

/// The behavior and host services of a palette surface.
public sealed class PaletteSurface {
    #region Static Variables

    /// A window overlay that opens a new tab or fills a shown Start Page.
    public static readonly PaletteSurface NewTab = new(name: "newTab", startsNewTab: true, offersCommands: true,
        offersRestingCommands: true, offersSettings: true, offersAlternateOpenings: true, followsWindow: true, requiresStartPage: false,
        opensNatively: false, usesRememberedTabAsStandIn: false, opensAtField: appearance => appearance.Address.OpensNewTabAtField);

    /// A window overlay that edits the location of its source.
    public static readonly PaletteSurface Location = new(name: "location", startsNewTab: false, offersCommands: true,
        offersRestingCommands: true, offersSettings: true, offersAlternateOpenings: true, followsWindow: true, requiresStartPage: false,
        opensNatively: false, usesRememberedTabAsStandIn: false, opensAtField: appearance => !appearance.Address.OpensAddressCentered);

    /// The field in a particular Start Page card.
    public static readonly PaletteSurface Embedded = new(name: "embedded", startsNewTab: false, offersCommands: true,
        offersRestingCommands: false, offersSettings: true, offersAlternateOpenings: false, followsWindow: false, requiresStartPage: true,
        opensNatively: false, usesRememberedTabAsStandIn: false);

    /// A Quick Window field whose address opens in the same native destination.
    public static readonly PaletteSurface Detached = new(name: "detached", startsNewTab: false, offersCommands: false,
        offersRestingCommands: false, offersSettings: false, offersAlternateOpenings: false, followsWindow: false, requiresStartPage: false,
        opensNatively: true, usesRememberedTabAsStandIn: false, opensAtField: _ => true);

    /// A compact overlay whose opener uses the source tab for all address picks.
    public static readonly PaletteSurface Compact = new(name: "compact", startsNewTab: false, offersCommands: true,
        offersRestingCommands: true, offersSettings: true, offersAlternateOpenings: false, followsWindow: true, requiresStartPage: false,
        opensNatively: false, usesRememberedTabAsStandIn: false);

    /// The passive Start Page that previews a Space during a swipe, standing
    /// in for the tab the window shows on entering it.
    public static readonly PaletteSurface Preview = new(name: "preview", startsNewTab: false, offersCommands: true,
        offersRestingCommands: false, offersSettings: true, offersAlternateOpenings: false, followsWindow: false, requiresStartPage: false,
        opensNatively: false, usesRememberedTabAsStandIn: true);

    /// The surfaces in wire order.
    public static IReadOnlyList<PaletteSurface> All { get; } = [NewTab, Location, Embedded, Detached, Compact, Preview];

    #endregion

    #region Variables

    /// The surface's stable name.
    public string Name { get; }

    /// The default opening uses the new-tab path.
    public bool StartsNewTab { get; }

    /// The host can run window commands.
    public bool OffersCommands { get; }

    /// The surface shows commands before the person types.
    public bool OffersRestingCommands { get; }

    /// The host can open Settings destinations.
    public bool OffersSettings { get; }

    /// Navigation rows offer alternate modifier choices.
    public bool OffersAlternateOpenings { get; }

    /// The source follows the window's shown content.
    internal bool FollowsWindow { get; }

    /// The source must be the Start Page of the card it appears on.
    internal bool RequiresStartPage { get; }

    /// The host navigates a native destination in place.
    internal bool OpensNatively { get; }

    /// The source is the tab the window shows on entering the Space, for a read-only Start Page preview.
    internal bool UsesRememberedTabAsStandIn { get; }

    /// Whether the palette opens at an address field along the window's top
    /// or bottom, as the person chose.
    internal Func<DeviceAppearance, bool> OpensAtField { get; }

    #endregion

    #region Constructors

    /// Creates one surface with its navigation and host facts.
    private PaletteSurface(string name, bool startsNewTab, bool offersCommands, bool offersRestingCommands, bool offersSettings,
        bool offersAlternateOpenings, bool followsWindow, bool requiresStartPage, bool opensNatively, bool usesRememberedTabAsStandIn,
        Func<DeviceAppearance, bool>? opensAtField = null) {
        Name = name;
        StartsNewTab = startsNewTab;
        OffersCommands = offersCommands;
        OffersRestingCommands = offersRestingCommands;
        OffersSettings = offersSettings;
        OffersAlternateOpenings = offersAlternateOpenings;
        FollowsWindow = followsWindow;
        RequiresStartPage = requiresStartPage;
        OpensNatively = opensNatively;
        UsesRememberedTabAsStandIn = usesRememberedTabAsStandIn;
        OpensAtField = opensAtField ?? (_ => false);
    }

    #endregion

    #region Actions - Lookup

    /// Finds the surface by its stable name.
    public static PaletteSurface? Named(string? name) => All.FirstOrDefault(surface => surface.Name == name);

    #endregion

    #region Actions - Ranking

    /// The tab the rows leave out for `source`: the tab the palette speaks
    /// for, except a stand-in, whose place the previewed Start Page takes and
    /// which it lists, as the Start Page the window lands on does.
    internal Guid? ExcludedTab(Guid? source) => UsesRememberedTabAsStandIn ? null : source;

    #endregion
}
