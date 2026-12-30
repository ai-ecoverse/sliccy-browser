namespace CrestCore.Contracts;

/// A starting bar the editor offers, which replaces where every piece stands
/// and leaves the bar on its edge. A preset travels as its index in `All`,
/// so `All` is append-only.
public sealed class BarPreset {
    #region Static Variables

    /// Crest's own, which a device starts with.
    public static readonly BarPreset Crest = new(name: "crest", title: "Crest",
        row: [BarPiece.Back, BarPiece.Forward, BarPiece.Address, BarPiece.Tabs], lead: BarPiece.Site, trail: BarPiece.Reload,
        column: [BarPiece.NewTab, BarPiece.Share, BarPiece.Find, BarPiece.Reader]);

    /// Every button within reach of the right thumb.
    public static readonly BarPreset RightHand = new(name: "rightHand", title: "Right Hand",
        row: [BarPiece.Address, BarPiece.Back, BarPiece.NewTab, BarPiece.Tabs], lead: BarPiece.Site, trail: BarPiece.Reload,
        column: [BarPiece.Share, BarPiece.Save, BarPiece.Find, BarPiece.Forward]);

    /// The address alone, as wide as the bar.
    public static readonly BarPreset AddressOnly = new(name: "addressOnly", title: "Address Only",
        row: [BarPiece.Address], lead: BarPiece.Site, trail: null,
        column: [BarPiece.Back, BarPiece.Forward, BarPiece.NewTab, BarPiece.Tabs]);

    /// The shown Space's crest beside the tabs.
    public static readonly BarPreset Spaces = new(name: "spaces", title: "Spaces",
        row: [BarPiece.Back, BarPiece.Address, BarPiece.Spaces, BarPiece.Tabs], lead: BarPiece.Site, trail: BarPiece.Reload,
        column: [BarPiece.NewTab, BarPiece.Share, BarPiece.Find, BarPiece.Forward]);

    public static IReadOnlyList<BarPreset> All { get; } = [Crest, RightHand, AddressOnly, Spaces];

    #endregion

    #region Variables

    private readonly IReadOnlyList<BarPiece> row;
    private readonly BarPiece? lead;
    private readonly BarPiece? trail;
    private readonly IReadOnlyList<BarPiece> column;

    public string Name { get; }

    /// What the editor calls the preset.
    [Localized]
    public string Title { get; }

    #endregion

    #region Constructors

    private BarPreset(string name, string title, IReadOnlyList<BarPiece> row, BarPiece? lead, BarPiece? trail,
        IReadOnlyList<BarPiece> column) {
        this.row = row;
        this.lead = lead;
        this.trail = trail;
        this.column = column;
        Name = name;
        Title = title;
    }

    #endregion

    #region Actions - Laying out

    /// The preset's bar as the person's own at `revision`, on the edge `kept`.
    internal BarLayout Layout(BarEdge kept, long revision) =>
        new(kept, row, lead, trail, column, IsCustomized: true, IsReadOnly: false, revision);

    #endregion
}
