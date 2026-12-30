using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of the Library button of the Space `SpaceId`: each of the
/// Library's lists, which opens it on its own. A compact shell's lists the
/// Library's views as its picker does, everything first, since a bar that
/// folds the button away leaves only this menu to open the Library. A locked
/// Space answers no rows.
public sealed record LibraryMenu(Guid WorkspaceId, Guid WindowId, Guid SpaceId) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (MenuSpace.Unlocked(app, WorkspaceId, WindowId, SpaceId) is not { } scope) return new([]);
        return new MenuBuilder()
            .Add(scope.Platform.SupportsCompactHeaderActions
                ? UtilitySurface.Views.Select(surface => surface.LibraryViewRow(scope))
                : UtilitySurface.Lists.Select(surface => surface.LibraryMenuRow(scope)))
            .Build();
    }

    #endregion
}
