using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where every piece of `Layout` stands as its editor shows it in the window
/// `Facts` give, whatever that window shows or hides, while `Stretch`, where
/// any, is being dragged. `Column` is what the platform knows of the pieces
/// down a side, the piece whose edge follows its grabber among them, and
/// `Editor` what it knows of the editor itself. `Carried`, where any, is the
/// piece a person carries, which the layout holds where it would land, and
/// `Sidebar` the side that keeps the window's own sidebar width until it does:
/// the one that had it as the piece was picked up, as the open tabs would take
/// it with them from one side to the other. Without one, the layout's sidebar
/// keeps it. Nothing changes, so an editor asks for each layout it draws, and
/// for a picture of one.
public sealed record StandLayout(DeviceLayout Layout, WindowFacts Facts, LayoutColumnFacts Column, LayoutEditorFacts Editor,
    LayoutStretch? Stretch, LayoutPiece? Carried, LayoutEdge? Sidebar) : Query<StandingLayout> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override StandingLayout Answer(CrestApp app) =>
        WindowLayoutPass.Editing(Layout, Facts, app.Device.Platform.WindowButtons, app.Device.Platform.LayoutSizes, Stretch, Sidebar)
            .Stand(Column, Editor, Carried);

    #endregion
}
