namespace CrestCore.Contracts;

/// What a carry lifted and where from: the row `Item` in the list `Section`
/// of the Space `SpaceId`, drawn by `Holder` (null for the window's sidebar)
/// as `Arrangement` orders it; the selection it lifted with it, as
/// `PrepareSidebarLift` previewed it, or null for a row lifted alone; the
/// selection a drop places; and where the lift may drop, as the core answered
/// when it began.
public sealed record CarryLift(CarriedItem Item, Guid SpaceId, CarrySection Section, Guid? Holder,
    CarryArrangement Arrangement, SelectedTabs? Picks, TabSelection Selection, DropTargetList Targets) {
    #region Variables

    /// The rows the lift shows as: the lifted row alone, or the top rows of
    /// its selection, each split of a section that holds splits as its one
    /// row.
    internal IReadOnlySet<CarryRowId> RowIds {
        get {
            if (Picks is null) return new HashSet<CarryRowId> { Item.Row };
            var members = Picks.Members.GroupBy(member => member.Id).ToDictionary(group => group.Key, group => group.First());
            return Picks.Roots.Select(root => members.TryGetValue(root.Id, out var member) && member.SplitGroupId is { } group
                && member.Placement.HoldsSplits ? new CarryRowId(SidebarRowKind.Split, group) : new CarryRowId(root.Kind, root.Id))
                .ToHashSet();
        }
    }

    /// The rows the lift takes out of the lists it leaves: its own rows, its
    /// folders and every member's row.
    internal IReadOnlySet<CarryRowId> HiddenRowIds {
        get {
            if (Picks is null) return new HashSet<CarryRowId> { Item.Row };
            HashSet<CarryRowId> hidden = [.. RowIds, .. Picks.FolderIds.Select(id => new CarryRowId(SidebarRowKind.Folder, id)),
                .. Picks.Members.Select(member => member.SplitGroupId is { } group
                    ? new CarryRowId(SidebarRowKind.Split, group) : new CarryRowId(SidebarRowKind.Tab, member.Id))];
            return hidden;
        }
    }

    #endregion

    #region Actions - Landing

    /// Whether the lift may land in `section`.
    internal bool Accepts(CarrySection section) =>
        Picks is null ? Item.AcceptedAloneBy(section) : section.Tabs is not null || Picks.FolderIds.Count > 0;

    /// Whether the lift may make a folder or split around the tab `tabId`.
    internal bool FoldsAround(Guid tabId) =>
        Picks is null ? Item.FoldsAroundAlone(tabId) : !Picks.Members.Any(member => member.Id == tabId);

    /// Whether the lift may join the cards the page shows for `spaceId`.
    internal bool JoinsCards(Guid spaceId) => Picks is null ? Item.JoinsCardsAlone(spaceId == SpaceId) : spaceId == SpaceId;

    /// Whether the lift may aim at `zone`: everywhere when it is refused
    /// outright, since the refusal shows wherever it aims.
    internal bool Offers(CarryZone zone) => Targets.Refusal is not null || zone.Target.IsOffered(Targets, zone.SpaceId ?? SpaceId);

    /// Where a drop into `list` lands: before the row `before`, or at its end
    /// when it is null, named by its Space when that is another than the
    /// lift's.
    internal SidebarLandingPlace Gap(ListDropTarget list, CarryRowId? before = null) =>
        new SidebarListGap(list.Section, list.FolderId, BeforeRowId: before?.Id,
            SpaceId: list.SpaceId == SpaceId ? null : list.SpaceId);

    #endregion
}
