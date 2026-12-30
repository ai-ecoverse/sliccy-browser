namespace CrestCore.Application;

/// One list as a library file holds it: each item's row, its value and its
/// place. Places leave room between them, so putting an item anywhere writes
/// that item's row alone.
internal sealed class LibraryList {
    #region Static Variables

    /// The room left between two neighbours when a list is first written.
    private const long Spacing = 1L << 20;

    public static readonly LibraryList Empty = new([], [], []);

    #endregion

    #region Variables

    private readonly IReadOnlyList<object> items;
    private readonly string[] keys;
    private readonly long[] places;

    /// The items in order, the very list this was made from.
    public IReadOnlyList<object> Items => items;

    public IReadOnlyList<string> Keys => keys;

    #endregion

    #region Constructors

    public LibraryList(IReadOnlyList<object> items, string[] keys, long[] places) {
        this.items = items;
        this.keys = keys;
        this.places = places;
    }

    #endregion

    #region Actions - Changes

    /// This list, known by `same`, an equal list of the very same items.
    public LibraryList Holding(IReadOnlyList<object> same) => new(same, keys, places);

    /// This list once it holds `next`, telling `changed` each row to write or
    /// remove: an item that is new, that differs, or that moved past others.
    public LibraryList Following(LibraryListKind kind, string space, IReadOnlyList<object> next, Action<LibraryEntry> changed) {
        if (ReferenceEquals(items, next)) return this;
        var held = new Dictionary<string, int>(keys.Length, StringComparer.Ordinal);
        for (int index = 0; index < keys.Length; index++) held[keys[index]] = index;
        var names = Named(kind, next);
        var earlier = new int[next.Count];
        for (int index = 0; index < names.Length; index++) earlier[index] = held.Remove(names[index], out int at) ? at : -1;
        foreach (string gone in held.Keys) changed(LibraryEntry.Removed(kind.Kind, space, gone));
        var placed = Placed(earlier);
        for (int index = 0; index < names.Length; index++) {
            var item = next[index];
            if (earlier[index] is >= 0 and var at && places[at] == placed[index] && (ReferenceEquals(items[at], item) || items[at].Equals(item))) continue;
            changed(new(kind.Kind, space, names[index], placed[index], Uploads: false, LibraryEntry.Encode(kind.Encode(item))));
        }
        return new(next, names, placed);
    }

    /// The row each item of `next` is kept in: its identity, and for a stored
    /// list that names an item twice, which the launch repairs, which of them.
    private static string[] Named(LibraryListKind kind, IReadOnlyList<object> next) {
        var seen = new Dictionary<Guid, int>(next.Count);
        var names = new string[next.Count];
        for (int index = 0; index < names.Length; index++) {
            var id = kind.Identity(next[index]);
            seen[id] = seen.TryGetValue(id, out int copies) ? ++copies : copies;
            names[index] = id.ToString("D").ToUpperInvariant() + (copies == 0 ? "" : "/" + copies);
        }
        return names;
    }

    /// A place for every item of a list whose items stood at `earlier` in this
    /// one, or nowhere when negative. The most items that still follow each
    /// other keep theirs. With no room left between two of those, every item
    /// gets a new place.
    private long[] Placed(int[] earlier) {
        var placed = new long[earlier.Length];
        var stays = Staying(earlier);
        for (int start = 0; start < earlier.Length;) {
            if (stays[start]) {
                placed[start] = places[earlier[start++]];
                continue;
            }
            int end = start;
            while (end < earlier.Length && !stays[end]) end++;
            long? before = start > 0 ? placed[start - 1] : null, after = end < earlier.Length ? places[earlier[end]] : null;
            long step = before is { } low && after is { } high ? (high - low) / (end - start + 1) : Spacing;
            if (step == 0) return [.. Enumerable.Range(1, earlier.Length).Select(index => index * Spacing)];
            long first = before is { } following ? following + step : after is { } preceding ? preceding - (end - start) * step : Spacing;
            for (int index = start; index < end; index++) placed[index] = first + (index - start) * step;
            start = end;
        }
        return placed;
    }

    /// Which items keep their place: a longest run of `earlier` that rises.
    private static bool[] Staying(int[] earlier) {
        var stays = new bool[earlier.Length];
        var tails = new List<int>();
        var previous = new int[earlier.Length];
        for (int index = 0; index < earlier.Length; index++) {
            if (earlier[index] < 0) continue;
            int low = 0, high = tails.Count;
            while (low < high) {
                int middle = (low + high) / 2;
                if (earlier[tails[middle]] < earlier[index]) low = middle + 1;
                else high = middle;
            }
            previous[index] = low > 0 ? tails[low - 1] : -1;
            if (low == tails.Count) tails.Add(index);
            else tails[low] = index;
        }
        for (int index = tails.Count > 0 ? tails[^1] : -1; index >= 0; index = previous[index]) stays[index] = true;
        return stays;
    }

    #endregion
}
