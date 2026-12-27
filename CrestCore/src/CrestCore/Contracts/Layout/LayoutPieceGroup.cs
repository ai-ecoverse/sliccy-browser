namespace CrestCore.Contracts;

/// A group of the pieces a person places, as the layout editor's tray lists
/// them: what the page shows, the tabs, the Spaces and the extras. Each lists
/// its members in the order the tray shows them. A group of buttons is one of
/// the extras; the actions themselves `OfferLayoutActions` offers by command.
/// No group lists the window's buttons and
/// Crest's menu, which every layout that may hold them keeps.
public sealed class LayoutPieceGroup {
    #region Static Variables

    /// The address field and the extensions pinned beside it.
    public static readonly LayoutPieceGroup Page = new(name: "page", title: "Page",
        members: [LayoutPieceKind.AddressField, LayoutPieceKind.PinnedExtensions]);

    public static readonly LayoutPieceGroup Tabs = new(name: "tabs", title: "Tabs",
        members: [LayoutPieceKind.OpenTabs, LayoutPieceKind.PinnedTabs]);

    public static readonly LayoutPieceGroup Spaces = new(name: "spaces", title: "Spaces",
        members: [LayoutPieceKind.SpaceSwitcher, LayoutPieceKind.SpaceSelector]);

    /// The widgets, a group to put buttons in, and the room that pushes pieces
    /// apart.
    public static readonly LayoutPieceGroup Extras = new(name: "extras", title: "Extras",
        members: [LayoutPieceKind.Widgets, LayoutPieceKind.Actions, LayoutPieceKind.FlexibleSpace]);

    /// Every group, in the order the tray shows them.
    public static IReadOnlyList<LayoutPieceGroup> All { get; } = [Page, Tabs, Spaces, Extras];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the tray calls the group.
    [Localized]
    public string Title { get; }

    /// The kinds in the group, in the order the tray shows them.
    public IReadOnlyList<LayoutPieceKind> Members { get; }

    #endregion

    #region Constructors

    private LayoutPieceGroup(string name, string title, IReadOnlyList<LayoutPieceKind> members) {
        Name = name;
        Title = title;
        Members = members;
    }

    #endregion
}
