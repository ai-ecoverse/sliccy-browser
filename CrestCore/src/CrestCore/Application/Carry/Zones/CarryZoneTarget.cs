using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a zone a platform drew lands a carry in: a list, a folder, the
/// saved tabs, a Space, or the page's cards. The middle of each tab row is a zone too, which the
/// core finds from the rows themselves.
///
/// Where zones overlap, the more specific wins, and a zone that outranks the
/// open room wins even over it.
[ContractUnion]
public abstract record CarryZoneTarget {
    #region Variables

    /// The list the zone lands in, or null for a zone that is no list.
    internal virtual CarrySection? Section => null;

    /// The zone takes a carry in, into a folder or around a tab, rather than
    /// among a list's rows, so it wins where the pointer itself is over it.
    internal virtual bool Nests => false;

    /// The zone wins even where the carry's open room is.
    internal virtual bool OutranksGap => false;

    /// The zone is the page, which yields to the nearest list beside it.
    internal virtual bool IsPage => false;

    /// How deep in folders the zone's list stands, of zones equally specific
    /// the deeper winning.
    internal virtual int NestingDepth => 0;

    #endregion

    #region Abstract Methods

    /// How specific the zone is, the more specific winning where zones
    /// overlap.
    internal abstract int Specificity { get; }

    /// Whether `targets` offers a lift the zone, drawn for `spaceId`.
    internal abstract bool IsOffered(DropTargetList targets, Guid spaceId);

    /// Whether `lift` may land in the zone.
    internal abstract bool Accepts(CarryLift lift);

    /// Where `aim` lands over `zone`, or null for nowhere.
    internal abstract CarryTarget? Aim(CarryAim aim, CarryZone zone);

    /// Where the zone drawn at `frame` stands once `layout` makes room for
    /// the carry, or null where the carry hides it.
    internal abstract LayoutFrame? Project(LayoutFrame frame, CarryZone zone, CarryLayout layout);

    #endregion

    #region Actions - Aiming

    /// The part of `frame`, along the line `arrangement` lays it out in, the
    /// pointer aims at the zone through.
    internal virtual LayoutFrame AimingFrame(LayoutFrame frame, CarryArrangement arrangement) => frame;

    #endregion
}
