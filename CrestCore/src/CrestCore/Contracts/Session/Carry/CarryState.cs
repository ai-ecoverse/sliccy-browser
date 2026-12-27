namespace CrestCore.Contracts;

/// A carry after one step, which a platform sends back with the next.
///
/// The carry holds `Pointer`, its last vertical `Direction` (-1, 0 or 1), the
/// carried row's frame when it began and where the pointer grabbed it, the
/// rows that ride along with it, those inside a folder placed from the
/// folder's own leading corner, the Space it is aimed into, what it aims at,
/// the landing the open room was laid out for, its `Layout` (null while the
/// core cannot lay it out), the shape it shows and the shape it last showed
/// over a target, the rule that refuses where it aims, and whether it has
/// entered the page's cards.
///
/// The rest is what views read, which the core works out again on every step:
/// the folder it aims into, the tab row it aims at, the split slot, the slots
/// each Space's tiles open, how the rows and marks of holders whose rows step
/// aside move, and for a carry the core cannot lay out, how rows move aside,
/// where the insertion line stands, and the room a list reserves for a row
/// arriving from another; and, for a carry let go now, the `Landing` it
/// settles in and the `Place` `PlaceSidebarLift` lands it at, null where a
/// rule refuses it or it aims at nothing.
public sealed record CarryState(CarryPoint Pointer, int Direction, LayoutFrame Lifted, CarryPoint Grab,
    IReadOnlyList<CarryRow> Carried, Guid? AimedSpaceId, CarryTarget? Target, CarryTarget? GapTarget,
    CarryLayout? Layout, CarryShape? Shape, CarryShape? LastShape, Rejection? Refusal, bool EnteredPage,
    Guid? TargetedFolderId, CarryOnTab? TabDrop, CarryIntoSplit? SplitInsertion, IReadOnlyList<CarryPinSlots> Pins,
    IReadOnlyList<CarryRowShift> Shifts, IReadOnlyList<CarryMarkShift> MarkShifts, CarryAnchor? Marker,
    double Reservation, LayoutFrame? Landing, SidebarLandingPlace? Place) {
    #region Actions - Reflecting

    /// The carry as `CarryScene.Reflected` turns the scene it was aimed over:
    /// every frame and point turned round, the grab counted from the lifted
    /// row's other side. Which row, list or part it names stays as it is, and
    /// so does how far rows and marks move aside, which counts from the
    /// leading end either way. Its own inverse.
    internal CarryState Reflected() => this with {
        Pointer = Pointer.Reflected(),
        Lifted = Lifted.Reflected(),
        Grab = Grab with { X = Lifted.Width - Grab.X },
        Carried = [.. Carried.Select(row => row with { Frame = row.Frame.Reflected() })],
        Target = Target?.Reflected(),
        GapTarget = GapTarget?.Reflected(),
        Layout = Layout?.Reflected(),
        TabDrop = TabDrop?.Reflected(),
        Landing = Landing?.Reflected(),
    };

    #endregion
}
