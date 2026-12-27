using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where `Dragged`, a button or a group of them, goes in the group or the
/// button `Piece` with the pointer at `Pointer`, or none where it goes beside
/// it: over a thin strip at either end of the run `Piece` stands in, past
/// them, or with no room for it there. `Frame` is where the editor drew `Piece`
/// as the drag began, `Form` how it stands there, and `SharesBar` whether in
/// one of a bar's two rows, where only one line of buttons fits. A button
/// dragged out of `Piece` aims among the others there, and keeps the place it
/// had while `Previous` names it and the pointer is over it. `Previous` is the
/// last answer's target, which holds until the pointer is clearly nearer
/// another, or null where that was none. Nothing changes, so an editor asks as the
/// pointer moves.
public sealed record AimLayoutGroup(LayoutPiece Piece, LayoutFrame Frame, LayoutForm Form, bool SharesBar, LayoutPiece Dragged,
    CarryPoint Pointer, bool ReadsRightToLeft, LayoutGroupTarget? Previous) : Query<LayoutGroupAim> {
    #region Static Variables

    /// How far in from either end of the run a drop still goes beside the
    /// piece, and the most of the run that takes.
    private const double EndReach = 6;
    private const double MostEndShare = 0.125;

    #endregion

    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutGroupAim Answer(CrestApp app) =>
        new(ReadsRightToLeft ? Target(Frame.Reflected(), Pointer.Reflected()) : Target());

    /// The place `Dragged` goes in, where the frame and the pointer count from
    /// the window's leading edge.
    internal LayoutGroupTarget? Target() => Target(Frame, Pointer);

    private LayoutGroupTarget? Target(LayoutFrame frame, CarryPoint pointer) {
        if (Piece.Id == Dragged.Id || frame.IsEmpty || Piece.Actions is not { } actions || Dragged.Actions is not { } joining) return null;
        var aimed = Previous?.PieceId == Piece.Id ? Previous : null;
        var (along, length) = Form.IsAcross ? (pointer.X - frame.X, frame.Width) : (pointer.Y - frame.Y, frame.Height);
        // Once in the group, it takes half as much to leave as to stay out.
        var end = Math.Min(EndReach, length * MostEndShare) / (aimed is null ? 1 : 2);
        if (along < end || along > length - end) return null;
        var spots = new LayoutGroupSpots(actions, joining, Form, oneLine: SharesBar);
        return spots.Nearest((pointer.X - frame.X) / frame.Width, (pointer.Y - frame.Y) / frame.Height, aimed) is { } spot
            ? new(Piece.Id, spot.Index, spot.Split) : null;
    }

    #endregion
}
