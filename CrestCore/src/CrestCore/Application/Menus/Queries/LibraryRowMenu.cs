using CrestCore.Application;

namespace CrestCore.Contracts;

/// A page in a Library list or grid. Only records attached to this row
/// appear, so a paired result can forget one without removing the other.
/// Removing its history takes every visit the row stands for, and no other. A
/// tab a sync closed with others offers to restore them all.
public sealed record LibraryRowMenu(Guid WorkspaceId, Guid WindowId, Guid SpaceId, UtilitySurface Surface,
    IReadOnlyList<LibraryRecord> History, LibraryRecord? Archive) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (MenuSpace.Unlocked(app, WorkspaceId, WindowId, SpaceId) is not { } scope) return new([]);
        var visits = History.Select(record => record.Id).ToHashSet();
        var history = Surface.Includes(UtilitySurface.History)
            ? scope.Session.GroupHistory(scope.Space).FirstOrDefault(entry => visits.Contains(entry.Id)) : null;
        var archive = Archive is not null && Surface.Includes(UtilitySurface.Archive)
            ? scope.Space.ArchivedTabs.FirstOrDefault(entry => entry.Tab.Id == Archive.Id) : null;
        var menu = new MenuBuilder();
        if (archive is not null && SyncedTabRestore.Of(archive, SyncedTabRestore.Counts(scope.Space)) is { } restore) {
            menu.Add(new MenuActionRow(MenuLabel.RestoreSyncedTabs.Counting(restore.Count), new SymbolMenuIcon("arrow.uturn.backward"),
                new RestoreSyncedRow(WorkspaceId, SpaceId, restore)));
        }
        if ((history?.Url ?? archive?.Tab.Url) is { } url) menu.Add(FilterLibraryWebsite.Rows(scope, Surface, new WebAddress(url).Host));
        menu.Separator();
        if (archive is not null && Archive is not null) {
            menu.Add(new MenuActionRow(MenuLabel.RemoveArchivedTab.Plain(), new SymbolMenuIcon(UtilitySurface.Archive.Symbol),
                new RemoveLibraryRecord(WorkspaceId, SpaceId, Surface, new(scope.Space.ProfileId, [], [Archive], [])), IsDestructive: true));
        }
        if (history is not null) {
            menu.Add(new MenuActionRow(MenuLabel.RemoveHistoryEntry.Plain(), new SymbolMenuIcon(UtilitySurface.History.Symbol),
                new RemoveLibraryRecord(WorkspaceId, SpaceId, Surface, new(scope.Space.ProfileId, History, [], [])), IsDestructive: true));
        }
        return menu.Build();
    }

    #endregion
}
