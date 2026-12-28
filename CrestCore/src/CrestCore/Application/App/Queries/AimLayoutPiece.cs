using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where `Carried` lands in the layout its editor stood as `Drawn` asked when
/// it was picked up, held `Grab` of the way across it, with the pointer at
/// `Pointer`. `Previous` is the last answer, or null where there was none.
/// Where that put the piece in with other buttons and the layout keeps it
/// there, `Opened` is where they draw now, and `Spot` the room they opened for
/// it. Nothing changes, so an editor asks as the pointer moves.
///
/// Buttons that open a spot for the piece draw larger than they stood, so once
/// the pointer leaves what picked that spot, while it is over them, the piece
/// aims by them as they draw now. The spot may begin past the pointer, and the
/// piece aims that much further on until the pointer gets there, so the spot
/// stays the one it picked.
public sealed record AimLayoutPiece(StandLayout Drawn, LayoutPiece Carried, double Grab, CarryPoint Pointer, LayoutAim? Previous,
    LayoutFrame? Opened, LayoutFrame? Spot) : Query<LayoutAim> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutAim Answer(CrestApp app) {
        var previous = Previous?.Target as LayoutGroupTarget;
        var carried = new CarriedPiece(Drawn.Layout, Drawn.Facts, app.Device.Platform.LayoutSizes.Columns(Drawn.Facts.ColumnGap), Drawn.Answer(app), Carried, Grab, Pointer, previous);
        var target = carried.Target();
        var lead = Previous is not null && previous is not null && Spot is not null ? Previous.Following(Spot) : new(0, 0);
        if (previous is not null && target != previous && Opened is not null && carried.IsOver(Opened)
            && carried.Pieces.FirstOrDefault(piece => piece.Id == previous.PieceId) is { } stood)
            target = (carried with { Pointer = new(Pointer.X + lead.X, Pointer.Y + lead.Y) }).Target(stood, Opened) ?? target;
        return new(target, target?.Along, target?.Into, Pointer, lead, IsNew: target != Previous?.Target);
    }

    #endregion
}
