using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where `Carried` lands in the layout its editor stood as `Drawn` asks when a
/// finger lifted it, with the finger at `Pointer`, counted as the editor's
/// frames are. `IsNew` says it comes from the tray, and `Held` is the last
/// answer's edge, which keeps the piece a little past its border. The first
/// place the finger might mean that breaks no rule is the one. A side widens
/// for its rows only so far, and a row that would need more takes no more.
/// Nothing changes, so an editor asks as the finger moves.
public sealed record AimTouchLayoutPiece(StandTouchLayout Drawn, LayoutEditFacts Facts, LayoutPiece Carried, bool IsNew, CarryPoint Pointer,
    LayoutEdge? Held) : Query<TouchLayoutAim> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override TouchLayoutAim Answer(CrestApp app) {
        var layout = Drawn.Layout;
        var carried = new TouchCarriedPiece(layout, new TouchWindowPass(layout, Drawn.Facts).Run(), Drawn.Editor, Carried, IsNew, Pointer);
        var edge = carried.Edge(Held);
        LayoutProblem? problem = null;
        foreach (var target in carried.Targets(edge)) {
            var edited = new EditDeviceLayout(layout, new MoveLayoutPiece(Carried, target), Facts).Answer(app);
            if (edited.Problem is null) return WidensTooFar(edited.Layout)
                ? new(null, edge, null, LayoutProblem.SideRowFull) : new(target, edge, edited.Layout, null);
            problem ??= edited.Problem;
        }
        return new(null, edge, null, problem);
    }

    /// Whether `edited` widens a side's row past the widest side. One that
    /// already stood wider may still be made narrower.
    private bool WidensTooFar(DeviceLayout edited) {
        var before = Drawn.Layout.Regions.SelectMany(region => region.Items).OfType<LayoutRow>().ToDictionary(row => row.Id, TouchSide.RowWidth);
        return edited.Regions.Where(region => region.Edge.IsSide).SelectMany(region => new TouchSide(region).Overfull)
            .Any(row => TouchSide.RowWidth(row) > before.GetValueOrDefault(row.Id));
    }

    #endregion
}
