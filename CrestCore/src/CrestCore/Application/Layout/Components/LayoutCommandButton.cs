using CrestCore.Contracts;

namespace CrestCore.Application;

/// The buttons that run its piece's commands, one or a group of up to four:
/// one a cell a unit tall in the middle of its row, and a group divided as
/// its split says, taller where buttons stand over one another. It folds into
/// the row's More menu whole, as late as the last of its commands does, where
/// any of them works from a menu. One whose command a later build added keeps
/// its cell and offers nothing. Crest's menu is one too, whose piece names no
/// command.
internal sealed class LayoutCommandButton(LayoutPiece piece) : LayoutComponent(piece) {
    #region Variables

    private IReadOnlyList<LayoutActionCell> Cells => Piece.Actions?.Cells ?? [];

    private IEnumerable<CommandButton> Buttons => Cells.Select(cell => cell.Command?.Button).OfType<CommandButton>();

    /// How its split arranges every button it holds, which sizes it.
    private LayoutCellArrangement Arrangement => Piece.Actions?.Arrangement ?? LayoutCellArrangement.Whole;

    /// Zero, the last of all, where any of its commands' is.
    public override int FoldPriority =>
        Buttons.Select(button => button.FoldPriority).DefaultIfEmpty(Kind.FoldPriority).MaxBy(order => order == 0 ? int.MaxValue : order);

    public override bool OffersMenuRow => Buttons.Any(button => button.View.WorksFromMenu);

    public override bool KeepsWindowCorner => base.KeepsWindowCorner || Buttons.Any(button => button.KeepsWindowCorner);

    public override bool MaySpanBarRows => Piece.Actions?.IsGroup == true;

    /// As many as its piece asks for, held to what its arrangement takes.
    public override int? ControlColumns => FixedUnits;

    public override int FixedUnits => Math.Clamp(Piece.Units, Arrangement.LeastColumns, Arrangement.MostColumns);

    public override int RailCells => Math.Max(1, Cells.Count);

    #endregion

    #region Actions - Sizing

    /// A group stands as tall as a stack of its buttons where any stands over
    /// another, and down a rail a cell for each.
    protected override double? FixedHeight(LayoutSizingFacts facts) {
        if (facts.IsHeld || facts.SpansRows) return base.FixedHeight(facts);
        if (facts.Form.IsRail) return LayoutPieceKind.Span(RailCells);
        if (!Arranged(Cells.Count, facts).IsStacked) return base.FixedHeight(facts);
        return facts.InSide ? LayoutActions.SideStackPoints : LayoutActions.StackPoints;
    }

    /// Across a row, a group its arrangement lets a person widen takes from
    /// its fewest columns to its most; anything else has one width.
    protected override LayoutSpan? FormSpan(LayoutResizeFacts facts) => facts.Form.IsAcross && Arrangement.MostColumns > Arrangement.LeastColumns
        ? new(Arrangement.LeastColumns, Arrangement.LeastColumns, Arrangement.MostColumns, Grows: false) : null;

    #endregion

    #region Actions - Placing

    /// Where each button stands where `facts` say the piece draws, without
    /// those `hidden`: the rest fill the piece, which keeps its size, as its
    /// split arranges that many. Presses meet halfway between two buttons and
    /// halfway to the next piece, and reach over `band`, how deep the bar, the
    /// row or the rail stands across its run.
    public override LayoutActionPlaces Places(LayoutSizingFacts facts, IReadOnlySet<Guid> hidden, double band) {
        var shown = Cells.Where(cell => !hidden.Contains(cell.Id)).ToList();
        if (shown.Count == 0) return new([]);
        var sizing = Sizing(facts);
        var room = new LayoutFrame(0, 0, sizing.FixedWidth ?? 0, sizing.FixedHeight ?? 0);
        var arrangement = Arranged(shown.Count, facts);
        var frames = arrangement.Frames(room, LayoutPieceKind.GapPoints);
        var presses = arrangement.Presses(frames, Reach(room, facts, band), LayoutPieceKind.GapPoints);
        return new([.. shown.Select((cell, at) => new LayoutActionPlace(cell.Id, frames[at], presses[at]))]);
    }

    /// How `count` of its buttons stand where `facts` say it draws: one over
    /// another down a rail, side by side where a bar's row shares the bar with
    /// another, and anywhere else as its split says.
    private LayoutCellArrangement Arranged(int count, LayoutSizingFacts facts) =>
        LayoutCellArrangement.InRun(count, facts.Form, oneLine: facts.SharesBar && !facts.SpansRows)
        ?? (Piece.Actions?.Split ?? LayoutSplit.Columns).Arrangement(count);

    /// `room` with half the gap to the next piece on either side along its
    /// run, and all of `band` across it.
    private static LayoutFrame Reach(LayoutFrame room, LayoutSizingFacts facts, double band) {
        var (across, down) = facts.Form.IsAcross
            ? (facts.Grid.Gap, Math.Max(0, band - room.Height))
            : (Math.Max(0, band - room.Width), LayoutPieceKind.GapPoints);
        return new(room.X - across / 2, room.Y - down / 2, room.Width + across, room.Height + down);
    }

    #endregion

    #region Actions - Settings

    /// A group's buttons, the one picked among them, how they share their
    /// room where there is more than one way to, or where its place leaves
    /// one, and the actions that may join them; and whether a button leaves
    /// its row while it can't run. A group that holds nothing yet says how to
    /// fill it.
    public override IEnumerable<LayoutPieceRow> Settings(DescribedPiece piece) {
        if (Piece.Actions is not { IsGroup: true, Cells.Count: > 0 } group) {
            yield return new(Piece.HoldsNothing ? LayoutPieceSetting.FillsGroup : LayoutPieceSetting.JoinsAction, new LayoutJoiningControl());
            if (Cells is [var alone] && Hiding(alone, Piece.Id, piece) is { } hiding) yield return new(LayoutPieceSetting.HidesButton, hiding);
            yield break;
        }
        var picked = Cells.FirstOrDefault(cell => cell.Id == piece.Button);
        yield return new(LayoutPieceSetting.GroupButtons,
            new LayoutGroupButtonsControl(picked?.Id, picked is null ? null : Hiding(picked, picked.Id, piece)));
        var arrangement = piece.SharesBar ? LayoutPieceSetting.ArrangementInBarRow
            : piece.StandsInRail ? LayoutPieceSetting.ArrangementInRail : LayoutPieceSetting.Arrangement;
        IReadOnlyList<LayoutSplitOffer> offers = [.. group.SplitOffers()];
        if (offers.Count > 1 || (Cells.Count > 1 && arrangement != LayoutPieceSetting.Arrangement))
            yield return new(arrangement, new LayoutArrangementControl(offers.Count > 1 ? offers : []));
        yield return new(LayoutPieceSetting.JoinsAction, new LayoutJoiningControl());
    }

    /// The switch that has `cell`, a window's button `id`, leave its row while
    /// it can't run, for one that may.
    private static LayoutSwitchControl? Hiding(LayoutActionCell cell, Guid id, DescribedPiece piece) =>
        cell.Command?.Button?.View.MayHide == true ? piece.Switch(cell.Hides, new HideLayoutAction(id, !cell.Hides)) : null;

    #endregion
}
