namespace CrestCore.Contracts;

/// Adds a color at the end where Crest's harmony puts it. A third puts a second color that is still
/// Crest's back where the first now wants it. A fill that holds the most colors stays as it is.
public sealed record AddFillColor : FillEdit {
    #region Actions - Applying

    internal override FillDraft Edited(FillDraft draft) {
        var fill = draft.Fill.Harmonized(draft.CrestPlacedSecond);
        if (fill.Colors.Count == draft.Fill.Colors.Count) return draft;
        return draft with {
            Fill = fill,
            Stops = [.. draft.Stops, new(draft.NextKey, PlacedByCrest: true)],
            NextKey = draft.NextKey + 1,
            Shape = null
        };
    }

    #endregion
}
