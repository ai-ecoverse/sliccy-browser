using CrestCore.Contracts;

namespace CrestCore.Application;

/// One question of where an item carried along a strip would land, over a
/// strip that reads left to right, whose first `held` places hold an item.
internal sealed class StripPass {
    #region Variables

    private readonly StripScene scene;
    private readonly int? lifted;
    private readonly bool broughtIn;
    private readonly CarryPoint pointer;
    private readonly CarryPoint middle;
    private readonly int? previous;

    /// The places of the items the carry leaves in the strip, in order.
    private readonly IReadOnlyList<int> rest;

    private IReadOnlyList<LayoutFrame> Slots => scene.Slots;

    /// How tall the carried item stands: as its own place in the strip, or as
    /// those of a strip it has none in.
    private double ItemHeight => Slots.Count == 0 ? 0 : Slots[lifted ?? 0].Height;

    #endregion

    #region Constructors

    internal StripPass(StripScene scene, int held, int? lifted, bool broughtIn, CarryPoint pointer, CarryPoint grab, int? previous) {
        this.scene = scene;
        this.lifted = lifted is { } place && place >= 0 && place < held ? place : null;
        this.broughtIn = broughtIn;
        this.pointer = pointer;
        middle = new(pointer.X - grab.X, pointer.Y - grab.Y);
        this.previous = previous;
        rest = [.. Enumerable.Range(0, held).Where(place => place != this.lifted)];
    }

    #endregion

    #region Actions - Aiming

    internal StripAim Aim() {
        int? index = scene.Kind.Aim(this) ?? (scene.Kind.Exit == StripExit.HoldsLast ? previous ?? lifted : null);
        bool takesOut = index is null && lifted is not null && !broughtIn && scene.Kind.Exit == StripExit.TakesOut
            && rest.Count >= scene.Kind.Fewest;
        // An item over no place that would not leave goes back to its own.
        int? opened = index ?? (takesOut ? null : lifted);
        var standing = Standing(opened);
        List<StripShift> shifts = [];
        foreach (int place in rest)
            if (standing.Rest(place) is { } frame && (frame.X != Slots[place].X || frame.Y != Slots[place].Y))
                shifts.Add(new(place, frame.X - Slots[place].X, frame.Y - Slots[place].Y));
        return new(index, shifts, opened is null ? null : standing.Opened, takesOut, Moves: index is not null && index != lifted);
    }

    #endregion

    #region Actions - Places

    /// The place whose middle is nearest the carried item's.
    internal int? NearestPlace() {
        if (Slots.Count == 0) return null;
        double Distance(int place) => double.Hypot(middle.X - Slots[place].MidX, middle.Y - Slots[place].MidY);
        return Enumerable.Range(0, Slots.Count).MinBy(Distance);
    }

    /// The place of the cell the carried item's middle is in, each reaching
    /// over the gap after it: the first above or before them all, and never
    /// past the last.
    internal int? CellUnderItem() {
        if (Slots.Count == 0 || Slots[0].IsEmpty) return null;
        var first = Slots[0];
        double x = middle.X - first.X, y = middle.Y - first.Y;
        if (x < 0 || y < 0) return 0;
        int columns = Slots.TakeWhile(slot => slot.Y == first.Y).Count();
        double across = columns > 1 ? Slots[1].X - first.X : first.Width;
        // One line leaves the gap under it to the gap between its tiles.
        double down = columns < Slots.Count ? Slots[columns].Y - first.Y : first.Height + across - first.Width;
        int column = Math.Min((int)(x / across), columns - 1), line = Math.Min((int)(y / down), Slots.Count);
        return Math.Min((line * columns) + column, Slots.Count - 1);
    }

    /// The place of the share of the strip's width the carried item's middle
    /// is in, or null once it is off the strip by more than its reach beside
    /// it, or half an item above or below. The strip shares its width among
    /// the places it shows, and takes an item where one stands or after the
    /// last, while it has room.
    internal int? ShareUnderItem() {
        var bounds = scene.Bounds;
        if (bounds.Width <= 0) return null;
        double beside = scene.Reach, above = ItemHeight / 2;
        if (!bounds.Inset(top: -above, leading: -beside, bottom: -above, trailing: -beside).Contains(middle.X, middle.Y)) return null;
        int places = Math.Min(rest.Count + 1, scene.Kind.Most ?? int.MaxValue), shown = Math.Max(Slots.Count, places);
        return Math.Clamp((int)((middle.X - bounds.X) / (bounds.Width / shown)), 0, places - 1);
    }

    /// The place after every item left in the strip the pointer has passed,
    /// as they stand around the place the last answer opened. An item with no
    /// room of its own yet is not one to pass.
    internal int? PlaceAfterPassed() {
        var standing = Standing(previous ?? lifted);
        return rest.Select(standing.Rest).OfType<LayoutFrame>().TakeWhile(frame => scene.Kind.Arrangement.Passes(pointer, frame)).Count();
    }

    #endregion

    #region Actions - Room

    /// Where the items left in the strip stand with room open for the carried
    /// one in the place `opened`, or closed up for null.
    private StripStanding Standing(int? opened) =>
        scene.Kind.Arrangement.GivesWay ? StripStanding.Along(Slots, rest, lifted, opened) : StripStanding.InPlaces(Slots, rest, opened);

    #endregion
}
