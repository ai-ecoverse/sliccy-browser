using CrestCore.Contracts;

namespace CrestCore.Application;

/// Where the items of a strip stand while one is carried: those left in it,
/// by the place each rests in, and the room opened for the carried one, null
/// where the strip opens none.
internal sealed class StripStanding {
    #region Variables

    internal LayoutFrame? Opened { get; private set; }

    private readonly Dictionary<int, LayoutFrame> frames = [];

    #endregion

    #region Constructors

    private StripStanding() { }

    /// The items `rest` moved from place to place among `slots`, leaving the
    /// one at `opened` free: how items all one size stand.
    internal static StripStanding InPlaces(IReadOnlyList<LayoutFrame> slots, IReadOnlyList<int> rest, int? opened) {
        var standing = new StripStanding { Opened = opened is { } open && open < slots.Count ? slots[open] : null };
        for (int index = 0; index < rest.Count; index++) {
            int place = index < opened || opened is null ? index : index + 1;
            if (place < slots.Count) standing.frames[rest[index]] = slots[place];
        }
        return standing;
    }

    /// The items `rest` one after another along the line of `slots`, each as
    /// long as it rests and as far from the next, with room as long as the
    /// `lifted` one after the first `opened` of them. With the room where the
    /// lifted one rests, each stands as measured, which may be on its way
    /// from one place to another. One not laid out yet takes no room.
    internal static StripStanding Along(IReadOnlyList<LayoutFrame> slots, IReadOnlyList<int> rest, int? lifted, int? opened) {
        var standing = new StripStanding();
        List<LayoutFrame> laid = [.. slots.Where(slot => !slot.IsEmpty)];
        if (laid.Count == 0) return standing;
        if (opened is not null && opened == lifted) {
            standing.Opened = slots[opened.Value];
            foreach (int place in rest.Where(place => !slots[place].IsEmpty)) standing.frames[place] = slots[place];
            return standing;
        }
        double gap = laid.Count > 1 ? laid[1].X - laid[0].MaxX : 0, start = laid[0].X;
        LayoutFrame Next(LayoutFrame item) {
            var placed = item with { X = start };
            start = placed.MaxX + gap;
            return placed;
        }
        List<int> items = [.. rest.Where(place => !slots[place].IsEmpty)];
        for (int index = 0; index <= items.Count; index++) {
            if (index == opened && lifted is { } carried) standing.Opened = Next(slots[carried]);
            if (index < items.Count) standing.frames[items[index]] = Next(slots[items[index]]);
        }
        return standing;
    }

    #endregion

    #region Actions - Placing

    /// Where the item that rests in `place` stands, or null for one with no
    /// place left or none yet.
    internal LayoutFrame? Rest(int place) => frames.GetValueOrDefault(place);

    #endregion
}
