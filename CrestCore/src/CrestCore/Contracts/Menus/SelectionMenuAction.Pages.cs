using CrestCore.Application;

namespace CrestCore.Contracts;

/// The rows that split, keep, copy, unload, archive or delete the tabs the
/// picks hold, and select every row or none.
public sealed partial class SelectionMenuAction {
    #region Static Variables

    public static readonly SelectionMenuAction CombineInSplitView = Committing(name: "combineInSplitView",
        MenuLabel.CombineInSplitView, symbol: "rectangle.split.2x1",
        subject => new SplitTabs(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Tabs, TargetTabId: null,
            Index: null),
        SidebarReselection.Cleared, offers: HoldsTabs);

    /// Dissolves the splits the picked tabs belong to, offered while one does.
    public static readonly SelectionMenuAction SeparateSplits = Committing(name: "separateSplits",
        MenuLabel.SeparateSelectedSplits, symbol: "rectangle.split.2x1.slash",
        subject => new SeparateSplits(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Tabs),
        SidebarReselection.Items,
        offers: subject => subject.Selected.Members.Any(member => member.SplitGroupId is not null));

    public static readonly SelectionMenuAction KeepPagesLoaded = Committing(name: "keepPagesLoaded", MenuLabel.KeepPagesLoaded,
        symbol: "lock", subject => new KeepTabsLoaded(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Selection,
            Keeps: true),
        SidebarReselection.Items, offers: HoldsTabs);

    public static readonly SelectionMenuAction StopKeepingPagesLoaded = Committing(name: "stopKeepingPagesLoaded",
        MenuLabel.StopKeepingPagesLoaded, symbol: "lock.open", Releasing, SidebarReselection.Items, offers: HoldsTabs);

    /// Copies the picked tabs to the end of the open tabs, and selects the
    /// copies.
    public static readonly SelectionMenuAction Duplicate = Committing(name: "duplicate", MenuLabel.DuplicateTabs,
        symbol: "plus.square.on.square",
        subject => new DuplicateTabs(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Tabs),
        SidebarReselection.Copies, offers: HoldsTabs, hasShortcut: true);

    /// Lets each picked tab's page go once the pages agree, and clears the
    /// selection, when the core would let them unload.
    public static readonly SelectionMenuAction Unload = new(name: "unload", MenuLabel.UnloadPages, symbol: "minus",
        offers: HoldsTabs, allows: subject => subject.Scope.Allows(Releasing(subject)),
        perform: (subject, turn) => {
            var releasing = Releasing(subject);
            if (subject.Scope.Refusal(releasing) is { } refusal) {
                turn.Announce(refusal);
                return;
            }
            // A platform that hosts its pages itself knows which of them, native views too, there is a page to put away for.
            var toPutAway = subject.Scope.Platform.Tabs.ManagesTabPageResidency
                ? turn.App.Pages.TabsToPutAway(subject.WorkspaceId, subject.WindowId, subject.SpaceId) : null;
            var durable = subject.Selected.Members
                .Where(member => member.Placement.IsDurable && toPutAway?.Contains(member.Id) != false)
                .Select(member => member.Id).ToArray();
            var putAway = durable.Length > 0 ? new PutAwayTabs(subject.WorkspaceId, subject.WindowId, subject.SpaceId, durable) : null;
            var current = subject.Selected.Members.Where(member => !member.Placement.IsDurable).Select(member => member.Id).ToArray();
            turn.UnloadTabs(subject.Scope, current, putAway, releasing,
                new ClearSidebarSelection(subject.SpaceId, turn.Place.Context.SelectionRevision));
        });

    /// Archives the picked open tabs, and the picked folders with their tabs,
    /// after preparing their pages for dismissal, and offers to take them back.
    public static readonly SelectionMenuAction Archive = Dismissing(name: "archive", MenuLabel.ArchiveSelectedTabs,
        symbol: "archivebox", Archiving, isDestructive: false,
        runs: (subject, turn) => Archiving(subject).OfferingUndo(turn.NextId(), Archived(subject.Count),
            new SelectionMenuChoice(subject.WorkspaceId, subject.SpaceId, subject.Selection, Archive!)));

    /// Deletes the picked tabs, including their saved or pinned records, and
    /// the picked folders with their tabs, empty ones too, after preparing
    /// their pages for dismissal.
    public static readonly SelectionMenuAction Delete = Dismissing(name: "delete", MenuLabel.DeleteTabs, symbol: "trash",
        subject => new DeleteTabs(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Selection),
        isDestructive: true, emptyLabel: MenuLabel.Delete);

    public static readonly SelectionMenuAction SelectAllTabs = Requesting(name: "selectAllTabs", MenuLabel.SelectAllTabs,
        symbol: "checkmark.circle", (subject, _) => new SelectAllSidebarItems(subject.SpaceId,
            [.. subject.Selected.Members.Select(member => member.Placement).Distinct()]),
        offers: HoldsTabsAlone);

    public static readonly SelectionMenuAction SelectAllItems = Requesting(name: "selectAllItems", MenuLabel.SelectAllItems,
        symbol: "checkmark.circle", (subject, _) => new SelectAllSidebarItems(subject.SpaceId, Sections: null),
        offers: subject => subject.HoldsFolders);

    public static readonly SelectionMenuAction DeselectAll = Requesting(name: "deselectAll", MenuLabel.DeselectAll,
        symbol: "xmark.circle",
        (subject, turn) => new ClearSidebarSelection(subject.SpaceId, turn.Place.Context.SelectionRevision), offers: _ => true);

    #endregion

    #region Actions - Archiving

    /// Archives the picks.
    private static CloseTabs Archiving(SelectionMenuSubject subject) =>
        new(subject.WorkspaceId, subject.WindowId, subject.SpaceId, subject.Selection);

    /// What the window says of `count` picked tabs once they are archived.
    internal static MenuTitle Archived(int count) =>
        count == 1 ? MenuLabel.TabArchived.Plain() : MenuLabel.TabsArchived.WithCount(count);

    #endregion
}
