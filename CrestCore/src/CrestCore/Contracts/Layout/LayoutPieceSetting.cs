namespace CrestCore.Contracts;

/// One thing a person sets of a piece in the layout editor: what it is
/// called, what it says under its control, and what a change of it plays
/// where it plays anything. A setting that says something else where the piece
/// stands otherwise is one of its own. A setting travels as its index in
/// `All`, so `All` is append-only.
public sealed class LayoutPieceSetting {
    #region Static Variables

    // Any piece

    public static readonly LayoutPieceSetting Size = new(name: "size", title: "Size");

    public static readonly LayoutPieceSetting Grows = new(name: "grows", title: "Grow",
        note: "Takes a share of the room the other pieces leave.");

    /// Whether a piece in a two-row bar takes both rows, at the bar's end
    /// nearest it.
    public static readonly LayoutPieceSetting SpansRows = new(name: "spansRows", title: "Both Rows",
        note: "Stands beside the bar’s rows at its nearer end.", showsByTouch: false);

    /// The same in a bar whose near end the window's buttons keep.
    public static readonly LayoutPieceSetting SpansRowsPastWindowButtons = new(name: "spansRowsPastWindowButtons", title: "Both Rows",
        note: "Stands beside the bar’s rows, at the end across from the window’s buttons.", showsByTouch: false);

    /// How a side's room is split with the one other piece that grows there.
    public static readonly LayoutPieceSetting Share = new(name: "share", title: "Share");

    // Buttons

    /// The buttons a group holds, one of which may be picked.
    public static readonly LayoutPieceSetting GroupButtons = new(name: "groupButtons", title: "Buttons");

    public static readonly LayoutPieceSetting HidesButton = new(name: "hidesButton", title: "Hide When Unavailable",
        note: "It leaves its place while it can’t be used, and comes back once you’ve moved away.");

    public static readonly LayoutPieceSetting HidesGroupButton = new(name: "hidesGroupButton", title: "Hide When Unavailable",
        note: "The others fill its place while it can’t be used. It comes back once you’ve moved away.");

    /// How a group's buttons share its room.
    public static readonly LayoutPieceSetting Arrangement = new(name: "arrangement", title: "Arrangement", showsByTouch: false);

    /// The same in one of a bar's two rows, too low to stack them.
    public static readonly LayoutPieceSetting ArrangementInBarRow = new(name: "arrangementInBarRow", title: "Arrangement",
        note: "In one of a bar’s two rows they stand side by side.", showsByTouch: false);

    /// The same down a rail, too narrow for two.
    public static readonly LayoutPieceSetting ArrangementInRail = new(name: "arrangementInRail", title: "Arrangement",
        note: "In a rail they stand one above another.", showsByTouch: false);

    public static readonly LayoutPieceSetting JoinsAction = new(name: "joinsAction", title: "Add Action…",
        note: "Up to four actions share one place. Another goes beside them.");

    public static readonly LayoutPieceSetting FillsGroup = new(name: "fillsGroup", title: "Add Action…",
        note: "Drag a button into the group, or add an action.");

    // The address field

    public static readonly LayoutPieceSetting ButtonsAtStart = new(name: "buttonsAtStart", title: "Buttons at Start");
    public static readonly LayoutPieceSetting ButtonsAtEnd = new(name: "buttonsAtEnd", title: "Buttons at End");

    public static readonly LayoutPieceSetting AddressDisplay = new(name: "addressDisplay", title: "Address",
        motion: DesignMotion.StyleChange);

    public static readonly LayoutPieceSetting AddressAlignment = new(name: "addressAlignment", title: "URL Alignment", showsByTouch: false);

    public static readonly LayoutPieceSetting AddressFill = new(name: "addressFill", title: "Fill");
    public static readonly LayoutPieceSetting AddressBorder = new(name: "addressBorder", title: "Border");

    public static readonly LayoutPieceSetting UsesAccentWhenEditing = new(name: "usesAccentWhenEditing", title: "Accent While Editing",
        note: "The ring around the field takes the Space’s color as you type.");

    public static readonly LayoutPieceSetting AnimatesIntoCommandPalette = new(name: "animatesIntoCommandPalette",
        title: "Grow Into the Palette", note: "The field grows into the command palette, rather than it opening in place.");

    /// Where New Tab opens the palette, for a field with room beside it.
    public static readonly LayoutPieceSetting NewTabPalette = new(name: "newTabPalette", title: "New Tab Palette", showsByTouch: false);

    /// Where editing the address opens the palette, for a field with room beside it.
    public static readonly LayoutPieceSetting AddressPalette = new(name: "addressPalette", title: "Address Palette", showsByTouch: false);

    public static readonly LayoutPieceSetting TintsPalette = new(name: "tintsPalette", title: "Tint the Palette",
        note: "The palette’s selected row takes the Space’s color.");

    // Spaces

    public static readonly LayoutPieceSetting SpaceIcons = new(name: "spaceIcons", title: "Look", motion: DesignMotion.StyleChange, showsByTouch: false);
    public static readonly LayoutPieceSetting IconSize = new(name: "iconSize", title: "Icon Size", showsByTouch: false);
    public static readonly LayoutPieceSetting SpaceSizing = new(name: "spaceSizing", title: "Spaces", motion: DesignMotion.StyleChange, showsByTouch: false);
    public static readonly LayoutPieceSetting SpaceScale = new(name: "spaceScale", title: "Space Size", showsByTouch: false);

    // Pinned tabs and extensions

    public static readonly LayoutPieceSetting PinsPerRow = new(name: "pinsPerRow", title: "Pins per Row");

    public static readonly LayoutPieceSetting PinsFillRow = new(name: "pinsFillRow", title: "Fill the Row",
        note: "A short last row stretches across the piece.");

    public static readonly LayoutPieceSetting KeepsRoom = new(name: "keepsRoom", title: "Fixed Size",
        note: "Keeps its whole size in a Space that pins fewer.", showsByTouch: false);

    public static readonly LayoutPieceSetting Alignment = new(name: "alignment", title: "Alignment", showsByTouch: false);

    // Open tabs and widgets

    public static readonly LayoutPieceSetting HidesTitle = new(name: "hidesTitle", title: "Hide Space Title",
        note: "Saved tabs stay open, and its menu shows on the line above the open tabs.", showsByTouch: false);

    public static readonly LayoutPieceSetting WidgetLook = new(name: "widgetLook", title: "Look", motion: DesignMotion.SpaceSwipe);

    public static IReadOnlyList<LayoutPieceSetting> All { get; } = [
        Size, Grows, SpansRows, SpansRowsPastWindowButtons, Share, GroupButtons, HidesButton, HidesGroupButton, Arrangement,
        ArrangementInBarRow, ArrangementInRail, JoinsAction, FillsGroup, ButtonsAtStart, ButtonsAtEnd, AddressDisplay, AddressFill,
        AddressBorder, UsesAccentWhenEditing, AnimatesIntoCommandPalette, NewTabPalette, AddressPalette, TintsPalette, SpaceIcons, IconSize,
        SpaceSizing, SpaceScale, PinsPerRow, PinsFillRow, KeepsRoom, Alignment, HidesTitle, WidgetLook, AddressAlignment
    ];

    #endregion

    #region Variables

    public string Name { get; }

    [Localized]
    public string Title { get; }

    /// What it says under its control, where it says anything.
    [Localized]
    public string? Note { get; }

    /// What a change of it plays, or null where nothing moves.
    public DesignMotion? Motion { get; }

    /// Whether it changes anything in a window a person arranges by touch, where
    /// a group's buttons stand in one line and the Spaces draw their own way.
    internal bool ShowsByTouch { get; }

    #endregion

    #region Constructors

    private LayoutPieceSetting(string name, string title, string? note = null, DesignMotion? motion = null, bool showsByTouch = true) {
        Name = name;
        Title = title;
        Note = note;
        Motion = motion;
        ShowsByTouch = showsByTouch;
    }

    #endregion

    #region Actions - Lookup

    public static LayoutPieceSetting? Named(string? name) => All.FirstOrDefault(setting => setting.Name == name);

    #endregion
}
