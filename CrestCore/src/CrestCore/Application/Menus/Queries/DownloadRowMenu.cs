using CrestCore.Application;

namespace CrestCore.Contracts;

/// The context menu of a download's row in the Downloads list of the Space
/// `SpaceId`, offering what the row's own controls offer, in this order: where a finished file can
/// go on this platform, then pause or recovery and the phase's own action,
/// then narrowing the Library's section `Surface` to the website it came from,
/// where it is listed in one, then removing the record. A locked Space, or a download that is gone or
/// another profile's, answers no rows.
public sealed record DownloadRowMenu(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid DownloadId,
    UtilitySurface? Surface = null) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (DownloadMenuSubject.Of(app, WorkspaceId, WindowId, SpaceId, DownloadId) is not { } subject) return new([]);
        var destinations = DownloadDestination.Offered(subject.Download, subject.Scope.Platform);
        var actions = DownloadRowAction.MenuActions(subject.Download);
        return new MenuBuilder()
            .Add(destinations.Select(destination => destination.Row(subject)))
            .Separator()
            .Add(actions.Where(action => !action.IsDestructive).Select(action => action.Row(subject)))
            .Separator()
            .Add(Surface is null ? [] : FilterLibraryWebsite.Rows(subject.Scope, Surface, subject.Download.SourceHost))
            .Separator()
            .Add(actions.Where(action => action.IsDestructive).Select(action => action.Row(subject)))
            .Build();
    }

    #endregion
}
