using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where a carry would land if it dropped now: among a list's rows, into a
/// folder, around a tab, among the saved tabs, in another Space, or among the page's cards.
[ContractUnion]
public abstract record CarryTarget {
    #region Variables

    /// The landing among a list's rows, or null for any other.
    internal virtual CarryInsert? Insertion => null;

    /// The row the carry lands on, which the rows hold still under the
    /// pointer, or null for a landing on no row.
    internal virtual CarryRowId? LandingRow => null;

    /// The folder the carry lands in, which shows it is aimed at.
    internal virtual Guid? TargetedFolderId => null;

    /// The tab row the carry lands around, which lights the part it aims at.
    internal virtual CarryOnTab? TabDrop => null;

    /// The slot the carry joins the page's cards at.
    internal virtual CarryIntoSplit? SplitInsertion => null;

    #endregion

    #region Abstract Methods

    /// Whether the lift's drop targets offer the landing at all.
    internal abstract bool IsOffered(CarryLift lift);

    /// The rule that refuses `lift` landing here, asked of the session
    /// through `check` where the session decides, or null when none does.
    internal abstract Rejection? Refusal(CarryLift lift, Func<SidebarLandingPlace, Rejection?> check);

    /// The shape a carried tab takes over the landing, given the shape it
    /// rests in.
    internal abstract CarryShape? Shape(CarryShape? resting);

    /// Where `PlaceSidebarLift` lands `lift` let go here, or null where the
    /// lift's drop targets name no such place.
    internal abstract SidebarLandingPlace? Place(CarryLift lift);

    #endregion

    #region Actions - Reflecting

    /// The landing as `CarryScene.Reflected` turns the scene it was aimed
    /// over, which leaves all but the frames it draws as they are. Its own
    /// inverse.
    internal virtual CarryTarget Reflected() => this;

    #endregion

    #region Actions - Settling

    /// Where a carry let go here settles as `pass` makes room for it: on the
    /// row it lands on, or nowhere for a landing on no row.
    internal virtual LayoutFrame? Landing(CarryPass pass) => LandingRow is { } row ? pass.Settled(row) : null;

    #endregion
}
