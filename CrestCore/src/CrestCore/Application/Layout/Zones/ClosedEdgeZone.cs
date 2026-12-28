using CrestCore.Contracts;

namespace CrestCore.Application;

/// The grip of an edge that is closed, at `opening`, and a little round it: a
/// piece let go there opens the edge.
internal sealed class ClosedEdgeZone(StandingOpening opening) : LayoutZone {
    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) => carried.IsOver(Reach) ? new LayoutOpenEdgeTarget(opening.Edge) : null;

    #endregion

    #region Actions - Measuring

    /// The grip and a little round it, and for the top edge the band a title
    /// bar keeps above it, where the bar would stand.
    private LayoutFrame Reach {
        get {
            var reach = opening.Frame.Grown(DesignSpacing.Small.Points, DesignSpacing.Small.Points);
            return opening.Edge == LayoutEdge.Top ? reach.Union(new LayoutFrame(reach.X, 0, reach.Width, 0)) : reach;
        }
    }

    #endregion
}
