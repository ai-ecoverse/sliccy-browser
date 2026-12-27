namespace CrestCore.Contracts;

/// What a starting layout for touch has to know of the device: the side the
/// person keeps the sidebar on, and whether the system draws a column of
/// buttons of its own beside the window, as on an open folding phone.
internal sealed record TouchLayoutPlace(LayoutEdge Primary, bool HasSystemColumn) {
    #region Static Variables

    /// What the system's column holds, in order: the page's buttons at its
    /// top, and the window's under the room between them.
    private static readonly IReadOnlyList<BrowserCommand> PageCommands =
        [BrowserCommand.Back, BrowserCommand.Forward, BrowserCommand.ReloadOrStop, BrowserCommand.ShowSiteControls];
    private static readonly IReadOnlyList<BrowserCommand> WindowCommands =
        [BrowserCommand.ToggleSidebar, BrowserCommand.NewTab, BrowserCommand.ToggleLibrary, BrowserCommand.OpenSettings];

    #endregion

    #region Variables

    /// The side that stands for the system's column, across from the sidebar,
    /// or null where the system draws none.
    public LayoutEdge? Column => HasSystemColumn ? Primary.Across : null;

    /// How wide the sidebar starts, in points, and how wide one of cards does.
    public double SidebarWidth => HasSystemColumn ? 248 : LayoutEdge.StandardSideWidth;
    public double CardsWidth => HasSystemColumn ? 330 : 380;

    #endregion

    #region Actions - Arranging

    /// `regions` as this device wears them. Beside the system's column, each
    /// button the column holds stands only there, and a row that held nothing
    /// else goes.
    public IReadOnlyList<LayoutRegion> Arranged(IReadOnlyList<LayoutRegion> regions) {
        if (Column is not { } column) return regions;
        var held = PageCommands.Concat(WindowCommands).Select(LayoutPart.Of).ToHashSet();
        return [
            .. regions.Select(region => region with {
                Items = [
                    .. LayoutItem.Revised(region.Items, piece => piece.Parts.Any(held.Contains) ? null : piece)
                        .Where(item => item is not LayoutRow { HoldsPieces: false })
                ]
            }),
            new(column, LayoutEdge.RailMinimumWidth, false, [
                .. PageCommands.Select(Row), LayoutPieceKind.FlexibleSpace.Placed(Guid.NewGuid(), inSideColumn: true), .. WindowCommands.Select(Row)
            ])
        ];
    }

    private static LayoutRow Row(BrowserCommand command) => new(Guid.NewGuid(), [LayoutPiece.Running(Guid.NewGuid(), command)]);

    #endregion
}
