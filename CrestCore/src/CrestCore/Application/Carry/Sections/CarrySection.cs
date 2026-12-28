namespace CrestCore.Contracts;

/// A list of a Space that a carried row stands in or may land in: the tabs
/// of one section, loose or in a folder, or the folders at one level.
[ContractUnion]
public abstract record CarrySection {
    #region Abstract Methods

    /// The section of the tabs the list holds, or null for a list of folders.
    internal abstract TabPlacement? Tabs { get; }

    /// The folder the list stands in, or null for a list at a Space's top.
    internal abstract Guid? ParentFolderId { get; }

    /// The list `targets` offers a lift to land in for this list of `spaceId`,
    /// or null when it offers none.
    internal abstract ListDropTarget? List(DropTargetList targets, Guid spaceId);

    /// Whether `targets` offers a lift this list of `spaceId`.
    internal abstract bool IsOffered(DropTargetList targets, Guid spaceId);

    /// The shape a carried tab rests in over this list as `arrangement` lays
    /// it out, or null for a list of folders, where it keeps its own.
    internal abstract CarryShape? RestingShape(CarryArrangement arrangement);

    #endregion
}
