namespace CrestCore.Contracts;

#region Types

/// One color of a fill being edited. `Key` is its own for as long as it stays, so a platform can follow
/// its handle as other colors come and go, and is never given to another color of the same draft.
/// `PlacedByCrest` says Crest put the color where it is and the person has not moved it since.
public sealed record FillStop(int Key, bool PlacedByCrest);

#endregion

/// A fill being edited in a color popover:
/// the `Fill`, what is known of each of its colors in the same order, the key the next color takes, and,
/// while linked colors move together, the `Shape` they turn from. <see cref="OpenedFillDraft"/> makes one
/// and <see cref="EditedFillDraft"/> applies each <see cref="FillEdit"/>. The platform holds it, and may
/// itself turn the fill's direction, move the one color of a fill that is no gradient, or drop the
/// `Shape` when the person links or unlinks the colors, so the next linked move starts from the colors
/// as they are then.
public sealed record FillDraft(ColorFill Fill, IReadOnlyList<FillStop> Stops, int NextKey, LinkedShape? Shape) {
    #region Variables

    /// Whether Crest placed the second color and the person has not moved it since, so a third reruns
    /// Crest's run from the first.
    internal bool CrestPlacedSecond => Stops is [_, { PlacedByCrest: true }, ..];

    /// The shape linked colors turn from: the one they already turn from, or the colors as they are.
    internal LinkedShape ShapeToTurn => Shape is { } shape && shape.Colors.Count == Fill.Colors.Count ? shape : new(Fill.Colors);

    /// This draft with a stop for every color. One whose stops are not as many as its colors takes them
    /// all as the person's, each with a key no color of it had before.
    internal FillDraft Keyed => Stops.Count == Fill.Colors.Count ? this : this with {
        Stops = [.. Enumerable.Range(NextKey, Fill.Colors.Count).Select(key => new FillStop(key, PlacedByCrest: false))],
        NextKey = NextKey + Fill.Colors.Count,
        Shape = null
    };

    #endregion

    #region Actions - Making

    /// `fill` as a color popover opens on it, every gradient running straight, its colors the person's.
    internal static FillDraft Opened(ColorFill fill) {
        ArgumentNullException.ThrowIfNull(fill);
        return new FillDraft(fill.Straight, [], NextKey: 0, Shape: null).Keyed;
    }

    #endregion

    #region Actions - Lookup

    /// Where the color with `key` stands in the fill, or null when none has it.
    internal int? PlaceOf(int key) => Stops.Index().Where(stop => stop.Item.Key == key).Select(stop => (int?)stop.Index).FirstOrDefault();

    #endregion
}
