namespace CrestCore.Contracts;

#region Intents

/// What a new tab shows: the page at `Address`, the native view `View`, or,
/// with neither, the Start Page. `Title` names a page until it loads and
/// reports its own; a page without one is titled by its host. A native view
/// titles and draws its tab itself.
public sealed record TabContent(string? Address, NativeView? View, string? Title);

#endregion

#region Rejections

/// The tab is in a split, and the section it would move to holds no splits,
/// so it moves only by leaving its split.
public sealed record CannotPinSplit(Guid TabId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Split View groups cannot be pinned. Separate the split first.";

    #endregion
}

/// The workspace no longer remembers the clear `ClearId`, of a Space's open
/// tabs or of tabs archived together, or none of the tabs it archived is left
/// in the archive to bring back.
public sealed record ClearedTabsGone(Guid ClearId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Those tabs are no longer in the Archive.";

    #endregion
}

/// The tab shows the Start Page and is its Space's only tab, so closing it
/// leaves nothing but its window to close.
public sealed record LastStartPage(Guid TabId) : Rejection;

/// The Space has no open tab to clear.
public sealed record NoCurrentTabs(Guid SpaceId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There are no tabs to clear.";

    #endregion
}

/// The Space has room for `Capacity` pinned tabs, and pinning more would pass
/// it. `InLayout` says it is the layout of the window that asked that has no
/// room for more, which the person is told as Pinned Tabs Is Full.
public sealed record PinnedTabsFull(int Capacity, bool InLayout = false) : Rejection {
    #region Variables

    /// What the person is told of a Space that holds no more.
    [Localized(Argument = nameof(Capacity))]
    public string Message => "A Space can hold up to %lld pinned tabs. Unpin tabs or select fewer tabs.";

    #endregion
}

/// The tab shows the Start Page, which has nothing to copy.
public sealed record StartPageNotCopied(Guid TabId) : Rejection;

#endregion
