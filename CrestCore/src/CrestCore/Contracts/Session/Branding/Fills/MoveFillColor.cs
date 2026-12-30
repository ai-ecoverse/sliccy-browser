namespace CrestCore.Contracts;

/// Moves the color with `Key` to `Color`, which makes it the person's. `Linked`, a gradient's other
/// colors orbit with it, from the shape they had when linked moves began. Otherwise no other color
/// moves, as when a person gives one color an exact code.
public sealed record MoveFillColor(int Key, BrandColor Color, bool Linked) : FillEdit {
    #region Actions - Applying

    internal override FillDraft Edited(FillDraft draft) {
        if (draft.PlaceOf(Key) is not { } place) return draft;
        var shape = Linked && draft.Fill.IsGradient ? draft.ShapeToTurn : null;
        return draft with {
            Fill = draft.Fill with {
                Colors = shape?.Moving(place, Color) ?? [.. draft.Fill.Colors.Select((color, at) => at == place ? Color : color)]
            },
            Stops = [.. draft.Stops.Select((stop, at) => at == place ? stop with { PlacedByCrest = false } : stop)],
            Shape = shape
        };
    }

    #endregion
}
