using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where a row's pieces stand along `Width`, as the platform measures them,
/// `Gap` apart: what gives way where the row runs short, folded into a More
/// menu `MoreWidth` wide where `Folds`, never those in `KeptInView`, as the
/// layout's description names them, and how the rest share the room.
/// Where `KeepsInReach`, as in the layout editor, a row that holds more than
/// fits narrows every piece until it fits.
public sealed record PlaceRow(LayoutRow Row, double Width, double Gap, bool Folds, double MoreWidth,
    IReadOnlyList<Guid> KeptInView, IReadOnlyList<LayoutMeasure> Measures, bool KeepsInReach) : Query<LayoutRowPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutRowPlacement Answer(CrestApp app) {
        Dictionary<Guid, LayoutMeasure> measured = [];
        foreach (var measure in Measures) measured.TryAdd(measure.ComponentId, measure);
        var entries = Row.Items.OfType<LayoutPiece>()
            .Where(piece => measured.ContainsKey(piece.Id))
            .Select(piece => new LayoutRowFit.Entry(LayoutComponent.Of(piece), measured[piece.Id].Least, measured[piece.Id].Full,
                measured[piece.Id].Grows, measured[piece.Id].Whole))
            .ToList();
        var kept = KeptInView.ToHashSet();
        return new LayoutRowFit(entries, Gap, Folds, MoreWidth, piece => kept.Contains(piece.Id), KeepsInReach).Fit(Width);
    }

    #endregion
}
