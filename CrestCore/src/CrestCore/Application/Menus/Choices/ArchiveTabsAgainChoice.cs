using CrestCore.Application;

namespace CrestCore.Contracts;

/// Archives again, after an Undo, the open tabs `TabIds` that Archive Tabs
/// sent to the Archive together, whose notice said `Message`. Only those
/// still there go, which the notice counts once some have gone; a tab filed
/// in the folder since stays.
public sealed record ArchiveTabsAgainChoice(Guid WorkspaceId, Guid SpaceId, IReadOnlyList<Guid> TabIds, MenuLabel Message) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (turn.WindowId is not { } window || MenuSpace.Unlocked(turn.App, WorkspaceId, window, SpaceId) is not { } scope) return;
        var held = TabIds.Where(id => scope.Space.Tabs.Any(tab => tab.Id == id)).ToArray();
        if (held.Length == 0) return;
        var picks = new SelectionPreview(WorkspaceId, SpaceId, held, []).Answer(turn.App).Selection;
        var message = held.Length == TabIds.Count ? Message.Plain() : SelectionMenuAction.Archived(held.Length);
        turn.TryCommit(new CloseTabs(WorkspaceId, window, SpaceId, picks).OfferingUndo(turn.NextId(), message, this), announces: true);
    }

    #endregion
}
