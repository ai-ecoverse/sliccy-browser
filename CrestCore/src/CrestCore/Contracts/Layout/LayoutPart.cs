namespace CrestCore.Contracts;

/// What a piece or a held button is to its layout, whatever its identity and
/// its size: its kind, and which command it runs where it is an action. A
/// layout holds each part once unless its kind allows many, so a command
/// stands in it once, in a bar, a side, a corner or an address field.
internal readonly record struct LayoutPart(LayoutPieceKind Kind, BrowserCommand? Command = null) {
    #region Variables

    /// What names the part's fixed identities.
    public string Name => Command?.Name ?? Kind.Name;

    #endregion

    #region Actions - Making

    /// The action that runs `command`.
    public static LayoutPart Of(BrowserCommand command) => new(LayoutPieceKind.Actions, command);

    #endregion
}
