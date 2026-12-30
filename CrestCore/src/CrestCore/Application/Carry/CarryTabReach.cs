namespace CrestCore.Application;

/// Where the middle of a tab's row takes a carry around the tab: where the
/// row is drawn; where it rests before the rows step aside for the open
/// room, which a pointer resting there reaches though the room pushed the
/// row out from under it; or over the row and the cluster its parts float
/// out in while they are open, which stands over everything beside the row.
internal sealed class CarryTabReach {
    #region Static Variables

    /// The middle of the row where it is drawn.
    internal static readonly CarryTabReach Drawn = new(name: "drawn", specificity: 2, outranksGap: false, closesRoom: false);

    /// The middle of the row where it rests, where the open room now stands:
    /// the room closes once the carry aims there, so the row comes back
    /// under the pointer.
    internal static readonly CarryTabReach Resting = new(name: "resting", specificity: 2, outranksGap: true, closesRoom: true);

    /// The row and the cluster its parts float out in, while they are open.
    internal static readonly CarryTabReach Open = new(name: "open", specificity: 4, outranksGap: true, closesRoom: false);

    internal static IReadOnlyList<CarryTabReach> All { get; } = [Drawn, Resting, Open];

    #endregion

    #region Variables

    internal string Name { get; }

    /// How specific the zone is, the more specific winning where zones
    /// overlap.
    internal int Specificity { get; }

    /// The zone wins even where the carry's open room is.
    internal bool OutranksGap { get; }

    /// A carry aimed through the zone closes the open room, so the rows
    /// stand where they rest.
    internal bool ClosesRoom { get; }

    #endregion

    #region Constructors

    private CarryTabReach(string name, int specificity, bool outranksGap, bool closesRoom) {
        Name = name;
        Specificity = specificity;
        OutranksGap = outranksGap;
        ClosesRoom = closesRoom;
    }

    #endregion
}
