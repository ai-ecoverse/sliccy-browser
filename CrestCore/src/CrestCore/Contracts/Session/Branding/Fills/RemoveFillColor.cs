namespace CrestCore.Contracts;

/// Takes out the color with `Key`, leaving the rest where they are. A fill keeps its last color.
public sealed record RemoveFillColor(int Key) : FillEdit {
    #region Actions - Applying

    internal override FillDraft Edited(FillDraft draft) {
        if (!draft.Fill.IsGradient || draft.PlaceOf(Key) is not { } place) return draft;
        return draft with {
            Fill = draft.Fill with { Colors = [.. draft.Fill.Colors.Where((_, at) => at != place)] },
            Stops = [.. draft.Stops.Where((_, at) => at != place)],
            Shape = null
        };
    }

    #endregion
}
