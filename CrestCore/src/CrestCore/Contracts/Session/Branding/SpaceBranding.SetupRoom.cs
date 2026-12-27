namespace CrestCore.Contracts;

/// A look as the room setup's window sits in draws it, as the Mac's
/// `BrowserSetupPaperRoom`: a sheet of paper in the look's Background colors, softened toward
/// parchment, or slate in the dark, so the window stands forward.
public sealed partial record SpaceBranding {
    #region Static Variables

    /// How far the look's colors soften toward the ground.
    private const double RoomSoftening = 0.35;

    #endregion

    #region Actions - Setup

    /// The room this look colors, over parchment and over slate.
    internal SetupRoomPaint SetupRoom() =>
        new(OverParchment: Room(DesignBrandPalette.Parchment.Brand), OverSlate: Room(DesignBrandPalette.Slate.Brand));

    /// The Background's colors softened toward `ground`, running along a line toward the Background's
    /// direction, whatever its own kind, as the room draws them.
    private DrawnFill Room(BrandColor ground) =>
        (BackgroundFill.Softened(ground, RoomSoftening) with { Kind = SpaceGradientKind.Linear }).Drawn();

    #endregion
}
